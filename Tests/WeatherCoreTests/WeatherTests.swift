import Foundation
import Testing
@testable import WeatherCore

struct WeatherTests {
    let sample: Sample
    let now: Date
    let brisbane: Town
    var store = WeatherStore()

    init() throws {
        sample = try Sample.load()
        now = try Date("2026-12-26T13:50:00Z", strategy: .iso8601)
        brisbane = sample.index.restore("qld-brisbane")
        store.refresh(from: sample, at: now)
    }

    func testReport(_ id: String) -> Report {
        store.report(for: sample.index.restore(id), at: now)
    }

    @Test func catalogue() throws {
        let expected: [String: Set<String>] = [
            "QLD": ["qld-brisbane", "qld-cairns", "qld-richmond"], "NSW": ["nsw-sydney", "nsw-richmond"],
            "ACT": ["act-canberra"], "TAS": ["tas-hobart"], "SA": ["sa-adelaide"],
            "NT": ["nt-darwin"], "WA": ["wa-perth"], "VIC": ["vic-melbourne"]
        ]
        #expect(sample.index.idsByState == expected)
        #expect(sample.index.search(" richmond ").map(\.label) == ["Richmond, NSW", "Richmond, QLD"])
        #expect(sample.index.search("QLD, rich").map(\.id) == ["qld-richmond"])
        #expect(sample.index.restore("nsw-richmond").state == "NSW")
        #expect(sample.index.restore("removed").id == sample.index.towns.first?.id)
        #expect(throws: SampleError.invalidIndex) { try TownIndex([brisbane, brisbane]) }
        #expect(throws: DecodingError.self) { try Sample(data: Data("{".utf8)) }
        #expect(throws: DecodingError.self) { try Sample(data: Data(#"{"towns":[]}"#.utf8)) }
    }

    @Test func missingStaleAndZero() {
        #expect(testReport("act-canberra").observation == nil)
        #expect(testReport("act-canberra").forecast?.rain == 0)
        #expect(testReport("nsw-richmond").forecast?.rain == nil)
        #expect(testReport("tas-hobart").forecast == nil)
        #expect(testReport("sa-adelaide").forecastStale)
        #expect(testReport("nsw-sydney").observationStale)
        #expect(testReport("qld-brisbane").observation?.station == "City Gardens")
        #expect(!testReport("qld-brisbane").observationStale)
        #expect(store.report(for: brisbane, at: now + 24 * 60).observationStale)
    }

    @Test func midnightIsLocal() {
        let later = now + 1200
        #expect(store.report(for: brisbane, at: later).forecast == nil)
        for id in ["wa-perth", "nt-darwin", "nsw-sydney"] {
            // Sydney already rolled over at issue time, Perth and Darwin have yet to.
            #expect(store.report(for: sample.index.restore(id), at: later).forecast != nil)
        }
    }

    @Test func matchingIsIndependentOfStation() {
        let remote = Town(id: "other", name: "Other", state: "QLD", zone: brisbane.zone,
                          stationID: brisbane.stationID, areas: ["inland"])
        #expect(store.report(for: remote, at: now).warningText == "No active warnings")
        let border = Town(id: "border", name: "Border", state: "QLD", zone: brisbane.zone,
                          stationID: nil, areas: ["river", "unknown"])
        let report = store.report(for: border, at: now)
        #expect(!report.warningsVerified)
        #expect(report.warnings.first?.id == "sample-storm")
        #expect(testReport("vic-melbourne").warningText == "Warnings unavailable")
    }

    @Test mutating func incompleteOrBadUpdatesCannotClearAlerts() {
        func batch(_ time: Date, complete: Bool = true, warnings: [Warning] = []) -> WarningUpdate {
            WarningUpdate(source: "sample", issued: time, coverage: ["river"], complete: complete,
                          warnings: warnings)
        }
        let invalid = Warning(id: "bad", title: "", area: "river", expires: now + 120)
        for update in [batch(now, complete: false), batch(now, warnings: [invalid]),
                       batch(now - 1), batch(now + 1)] {
            store.receive(update, at: now)
            let report = testReport("qld-brisbane")
            #expect(!report.warningsVerified)
            #expect(report.warnings.count == 1)
        }
        store.receive(batch(now + 1), at: now + 1)
        #expect(store.report(for: brisbane, at: now + 1).warningText == "No active warnings")
    }

    @Test func staleAndExpiredWarnings() {
        let stale = store.report(for: brisbane, at: now + WeatherStore.warningLifetime)
        #expect(!stale.warningsVerified)
        #expect(stale.warnings.count == 1)
        #expect(store.report(for: brisbane, at: now + 1800).warningText == "Warnings unavailable")
        #expect(store.report(for: sample.index.restore("wa-perth"), at: now + 300).warningText == "Warnings unavailable")
    }

    @Test mutating func activeWarningCanExpireWithinFreshCoverage() {
        let brief = Warning(id: "brief", title: "Sample warning", area: "river", expires: now + 10)
        store.receive(WarningUpdate(source: "sample", issued: now, coverage: ["river"],
                                    complete: true, warnings: [brief]), at: now)
        #expect(store.report(for: brisbane, at: now + 9).warnings.first?.id == "brief")
        #expect(store.report(for: brisbane, at: now + 10).warningText == "No active warnings")
        let darwin = testReport("nt-darwin")
        #expect(!darwin.warningsVerified)
        #expect(darwin.warnings.first?.id == "sample-flood")
    }

    @Test mutating func partialUpdateAddsButCannotRemoveWarnings() {
        let notice = Warning(id: "wind", title: "Wind warning", area: "river", expires: now + 60)
        let partial = WarningUpdate(source: "sample", issued: now, coverage: ["river"],
                                    complete: false, warnings: [notice])
        store.receive(partial, at: now)
        store.receive(partial, at: now)
        let report = testReport("qld-brisbane")
        #expect(report.warnings.map(\.id) == ["sample-storm", "wind"])
        #expect(!report.warningsVerified)
        #expect(testReport("wa-perth").warningText == "Warnings unavailable")
    }

    @Test func futureReadingsAndEmptyAreaListsFailClosed() {
        let earlier = store.report(for: brisbane, at: now - 3600)
        #expect(earlier.forecast == nil && earlier.observation == nil && !earlier.warningsVerified)
        let unmapped = Town(id: "unmapped", name: "Unmapped", state: "QLD", zone: brisbane.zone,
                            stationID: nil, areas: [])
        #expect(store.report(for: unmapped, at: now).warningText == "Warnings unavailable")
    }

    @Test func offlineOutageAndRecovery() {
        var cache = WeatherStore()
        Simulation.offline.refresh(&cache, sample: sample, cycle: 0, now: now)
        let cold = cache.report(for: brisbane, at: now)
        #expect(cold.observation == nil && cold.forecast == nil && !cold.warningsVerified)
        for cycle in 0...2 {
            let time = now + Double(cycle * 60)
            Simulation.outage.refresh(&cache, sample: sample, cycle: cycle, now: time)
            let report = cache.report(for: brisbane, at: time)
            #expect(report.observationStale == (cycle == 1))
            #expect(report.forecastStale == (cycle == 1))
            #expect(report.warnings.count == 1)
            #expect(report.warningsVerified == (cycle != 1))
        }
    }

    @Test func remoteSession() {
        var session = DisplaySession()
        session.show(.picker, at: now)
        session.tick(at: now + 120, idleSeconds: 60)
        #expect(session.screen == .picker)
        session.show(.glance, at: now + 121)
        session.interact(at: now + 160)
        session.tick(at: now + 210, idleSeconds: 60)
        #expect(session.screen == .glance)
        session.tick(at: now + 220, idleSeconds: 60)
        #expect(session.screen == .ambient)
        #expect(session.focus == .resume)
        session.interact(at: now + 221)
        #expect(session.screen == .glance)
        #expect(session.focus == .location)
    }
}
