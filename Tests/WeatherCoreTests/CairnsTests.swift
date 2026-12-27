import Foundation
import Testing
@testable import WeatherCore

private extension QueenslandLive.Result {
    init(days: [Forecast]?, observation: Observation?) {
        let town = CairnsSample.town
        self.init(locations: days.map { [town.id: .init(town: town, district: "test", days: $0)] },
                  stations: observation.map { ["031011": .init(id: "031011", wmo: CairnsStation.id,
                      description: town.name, district: "test", reading: $0)] })
    }

    var days: [Forecast]? { locations?[CairnsSample.town.id]?.days }
    var observation: Observation? { stations?["031011"]?.reading }
}

struct CairnsTests {
    private func success(at now: Date) -> QueenslandLive.Result {
        let day = Forecast(source: "test", issued: now, validDay: now, summary: "Fine", symbol: "sun.max",
                           high: 32, low: 23, rain: 0)
        let reading = Observation(source: "test", station: "Cairns Aero", measured: now, celsius: 28)
        return .init(days: [day], observation: reading)
    }

    @Test func schedulesIndependentUpdatesAndSkipsMissedSlots() {
        var dashboard = QueenslandLive.DashboardData()
        let noon = CairnsSample.reference
        #expect(dashboard.begin(at: noon) == [.forecast, .observation])
        dashboard.apply(success(at: noon))
        #expect(dashboard.begin(at: noon + 599).isEmpty)
        #expect(dashboard.begin(at: noon + 12 * 60) == [.observation])
        dashboard.apply(success(at: noon + 12 * 60))
        let wake = noon + (3 * 60 + 15) * 60
        #expect(dashboard.begin(at: wake) == [.forecast, .observation])
        dashboard.apply(success(at: wake))
        #expect(dashboard.begin(at: wake).isEmpty)
        #expect(dashboard.begin(at: wake + 10 * 60) == [.observation])
    }

    @Test func wakesOfflineThenRefreshesOnceWhenConnected() {
        let noon = CairnsSample.reference
        let wake = noon + 20 * 3600
        var dashboard = QueenslandLive.DashboardData()
        #expect(dashboard.begin(at: noon) == [.forecast, .observation])
        dashboard.apply(success(at: noon))
        #expect(dashboard.begin(at: wake, connected: false).isEmpty)
        #expect(dashboard.hasFailure && !dashboard.fetching)
        let offline = dashboard.report(for: CairnsSample.town, at: wake)
        #expect(offline.observation?.measured == noon && offline.observationStale)
        #expect(offline.forecast == nil && offline.warningText == "Warnings unavailable")
        #expect(dashboard.begin(at: wake + 5) == [.forecast, .observation])
        #expect(dashboard.begin(at: wake + 6).isEmpty)
        dashboard.apply(success(at: wake))
        #expect(!dashboard.hasFailure && !dashboard.fetching)
        #expect(dashboard.report(for: CairnsSample.town, at: wake + 7).observation?.measured == wake)
        #expect(dashboard.begin(at: wake + 7).isEmpty)
    }

    @Test func offlineMarksOnlyDueFeedsStaleWithoutStartingBackoff() {
        let noon = CairnsSample.reference
        var dashboard = QueenslandLive.DashboardData()
        #expect(dashboard.begin(at: noon) == [.forecast, .observation])
        dashboard.apply(success(at: noon))
        #expect(dashboard.begin(at: noon + 599, connected: false).isEmpty)
        #expect(!dashboard.hasFailure)
        #expect(dashboard.begin(at: noon + 600, connected: false).isEmpty)
        let report = dashboard.report(for: CairnsSample.town, at: noon + 600)
        #expect(report.observationStale && !report.forecastStale)
        #expect(dashboard.begin(at: noon + 601) == [.observation])
        dashboard.apply(success(at: noon + 601))
        #expect(!dashboard.hasFailure)
        #expect(dashboard.report(for: CairnsSample.town, at: noon + 601).forecast?.issued == noon)
    }

    @Test func retriesInterruptedUpdateWithoutBypassingMinimumInterval() {
        let noon = CairnsSample.reference
        var dashboard = QueenslandLive.DashboardData()
        #expect(dashboard.begin(at: noon) == [.forecast, .observation])
        dashboard.interrupt()
        dashboard.interrupt()
        #expect(dashboard.hasFailure && !dashboard.fetching)
        #expect(dashboard.begin(at: noon + 599).isEmpty)
        #expect(dashboard.begin(at: noon + 600) == [.forecast, .observation])
        dashboard.apply(success(at: noon + 600))
        #expect(!dashboard.hasFailure)
        #expect(dashboard.begin(at: noon + 1200) == [.observation])
    }

    @Test func failedForecastBacksOffIndependentlyAndRecoversBeforeNextIssue() {
        let noon = CairnsSample.reference
        var dashboard = QueenslandLive.DashboardData()
        for minute in stride(from: 0, through: 140, by: 10) {
            let now = noon + Double(minute * 60)
            let retry = [0, 10, 30, 70, 130].contains(minute)
            let requested = dashboard.begin(at: now)
            #expect(requested.contains(.forecast) == retry)
            #expect(requested.contains(.observation))
            let result = success(at: now)
            dashboard.apply(.init(days: minute >= 130 ? result.days : nil, observation: result.observation))
            #expect(dashboard.hasFailure == (minute < 130))
            #expect(!dashboard.report(for: CairnsSample.town, at: now).observationStale)
        }
        #expect(dashboard.report(for: CairnsSample.town, at: noon + 140 * 60).forecast?.issued == noon + 130 * 60)
    }

    @Test func maintainsScheduleAcrossSevenDaysWithOvernightGapsAndRepeatedFailures() {
        let start = CairnsSample.reference
        var dashboard = QueenslandLive.DashboardData()
        for day in 0..<7 {
            let wake = start + Double(day * 24 * 3600)
            #expect(dashboard.begin(at: wake, connected: false).isEmpty)
            #expect(dashboard.begin(at: wake) == [.forecast, .observation])
            dashboard.apply(success(at: wake))

            for slot in 1...6 {
                let now = wake + Double(slot * 600)
                #expect(dashboard.begin(at: now - 1).isEmpty)
                #expect(dashboard.begin(at: now) == [.observation])
                let recovered = slot >= 4
                dashboard.apply(.init(days: nil, observation: recovered ? success(at: now).observation : nil))
                let report = dashboard.report(for: CairnsSample.town, at: now)
                #expect(report.forecast?.issued == wake && !report.forecastStale)
                #expect(report.observation?.measured == (recovered ? now : wake))
                #expect(report.observationStale == !recovered)
                #expect(dashboard.hasFailure == !recovered)
            }
        }
    }

    @Test func newIssueTakesPriorityOverBackoffAndSuccessResetsRetries() {
        let slot = CairnsSample.reference + 195 * 60 // 15:15 AEST
        var dashboard = QueenslandLive.DashboardData()
        for start in [slot - 1200, slot - 600, slot] {
            #expect(dashboard.begin(at: start) == [.forecast, .observation])
            if start == slot {
                dashboard.apply(success(at: start))
            } else {
                dashboard.apply(.init(days: nil, observation: nil))
            }
        }
        let evening = slot + 350 * 60 // 21:05 AEST
        #expect(dashboard.begin(at: evening) == [.forecast, .observation])
        dashboard.apply(.init(days: nil, observation: success(at: evening).observation))
        let report = dashboard.report(for: CairnsSample.town, at: evening)
        #expect(report.forecast?.issued == slot && report.forecastStale)
        #expect(!report.observationStale)
        #expect(dashboard.begin(at: evening + 600) == [.forecast, .observation])
    }

    @Test func keepsLastReadingThroughOutageAndUsesNextDaysForecast() throws {
        let noon = CairnsSample.reference
        let xml = try CairnsSample.data("CairnsForecastSample", extension: "xml")
        let days = try CairnsForecast.parseDays(xml, at: noon)
        var dashboard = QueenslandLive.DashboardData()
        let reading = Observation(source: "test", station: "Cairns Aero", measured: noon, celsius: 28)
        #expect(dashboard.begin(at: noon) == [.forecast, .observation])
        dashboard.apply(.init(days: days, observation: reading))
        #expect(!dashboard.report(for: CairnsSample.town, at: noon).observationStale)
        #expect(dashboard.begin(at: noon + 600) == [.observation])
        dashboard.apply(.init(days: nil, observation: nil))
        #expect(dashboard.hasFailure)
        #expect(dashboard.report(for: CairnsSample.town, at: noon + 600).observationStale)
        #expect(!dashboard.report(for: CairnsSample.town, at: noon + 600).forecastStale)
        #expect(dashboard.report(for: CairnsSample.town, at: noon + 600).observation?.celsius == 28)
        #expect(dashboard.report(for: CairnsSample.town, at: noon + 12 * 3600).forecast?.high == 33)
        let recovery = Observation(source: "test", station: "Cairns Aero", measured: noon + 1200, celsius: 30)
        #expect(dashboard.begin(at: noon + 1200) == [.observation])
        dashboard.apply(.init(days: nil, observation: recovery))
        #expect(!dashboard.hasFailure && !dashboard.report(for: CairnsSample.town, at: noon + 1200).observationStale)
        #expect(dashboard.report(for: CairnsSample.town, at: noon + 1200).warningText == "Warnings unavailable")
    }

    @Test func liveXMLSelectsCairnsAeroAndAgesIndependently() throws {
        let station = """
        <product><amoc><identifier>IDQ60920</identifier></amoc><observations>
          <station wmo-id="94288" bom-id="031222"><period time-utc="2025-01-01T01:59:00+00:00">
            <level><element type="air_temperature">35</element></level>
          </period></station>
          <station wmo-id="94287" bom-id="031011" description="Cairns" stn-name="CAIRNS AERO" forecast-district-id="QLD_PW004"><period time-utc="2025-01-01T01:50:00+00:00">
            <level><element type="air_temperature">28.3</element></level>
          </period></station>
        </observations></product>
        """
        let now = CairnsSample.reference
        let observation = try #require(try QueenslandObservationXML.parse(Data(station.utf8), at: now)["031011"]?.reading)
        #expect(observation.celsius == 28 && observation.measured == now - 600)
        #expect(observation.source == "IDQ60920")
        let report = QueenslandLive.report(for: CairnsSample.town, at: now + 1200, forecast: nil, observation: observation)
        #expect(report.observationStale && report.forecast == nil)
        #expect(report.warningText == "Warnings unavailable")
    }

    @Test func selectsCairnsByLocalDay() throws {
        let xml = try CairnsSample.data("CairnsForecastSample", extension: "xml")
        let now = CairnsSample.reference
        let today = try #require(try CairnsForecast.parse(xml, at: now))
        #expect(today.source == "IDQ11295")
        #expect(today.high == 32 && today.low == 24 && today.rain == 40)
        #expect(today.summary == "Possible shower.")
        // UTC is still on 1 January. Cairns has moved to 2 January.
        let tomorrow = try #require(try CairnsForecast.parse(xml, at: now + 12 * 3600))
        #expect(tomorrow.high == 33 && tomorrow.low == nil && tomorrow.rain == 0)
        #expect(try CairnsForecast.parse(xml, at: now + 48 * 3600) == nil)
        #expect(try CairnsForecast.parse(xml, at: now - 3600) == nil)
    }

    @Test func rejectsMalformedOrWrongForecastProduct() throws {
        let xml = try CairnsSample.data("CairnsForecastSample", extension: "xml")
        let source = String(decoding: xml, as: UTF8.self)
        for invalid in [Data(xml.dropLast(20)), Data(source.replacingOccurrences(of: "IDQ11295", with: "IDQ11296").utf8)] {
            #expect(throws: SampleError.invalidData) {
                try CairnsForecast.parse(invalid, at: CairnsSample.reference)
            }
        }
    }

    @Test func usesLatestValidCairnsAeroReading() throws {
        let json = try CairnsSample.data("CairnsStationSample", extension: "json")
        let now = CairnsSample.reference
        let reading = try #require(try CairnsStation.parse(json, at: now))
        #expect(reading.station == "Cairns Aero" && reading.source == "IDQ60801.94287")
        #expect(reading.measured == now - 600 && reading.celsius == 28)
        let earlier = try #require(try CairnsStation.parse(json, at: now - 900))
        #expect(earlier.celsius == 26)
        let missing = Data(#"{"observations":{"data":[{"wmo":94287,"aifstime_utc":"20250101015000","air_temp":null}]}}"#.utf8)
        #expect(try CairnsStation.parse(missing, at: now) == nil)
        #expect(throws: DecodingError.self) { try CairnsStation.parse(Data("{".utf8), at: now) }
    }

    @Test func pilotUsesFixturesAndNeverReportsAnAllClear() throws {
        let sample = try Sample.load()
        let town = try #require(sample.index.search("Cairns QLD").first)
        let now = Date.now
        var store = WeatherStore()
        store.refresh(from: sample, at: now)
        let report = store.report(for: town, at: now)
        #expect(report.forecast?.high == 32 && !report.forecastStale)
        #expect(report.observation?.station == "Cairns Aero" && !report.observationStale)
        #expect(report.warningText == "Warnings unavailable")
        #expect(store.report(for: town, at: now + 1200).observationStale)
        store.failRefresh()
        #expect(store.report(for: town, at: now).forecastStale)
        #expect(store.report(for: town, at: now).warningText == "Warnings unavailable")
    }
}
