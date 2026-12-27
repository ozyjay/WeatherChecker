import Foundation
import Testing
@testable import WeatherCore

struct QueenslandTests {
    private let now = CairnsSample.reference

    private func area(_ code: String, _ name: String, high: Int) -> String {
        """
        <area aac="\(code)" description="\(name)" type="location" parent-aac="QLD_PW999">
          <forecast-period start-time-local="2025-01-01T00:00:00+10:00">
            <element type="air_temperature_maximum">\(high)</element>
          </forecast-period>
        </area>
        """
    }

    private func forecasts(_ areas: String) throws -> [String: QueenslandForecast.Location] {
        let xml = """
        <product><amoc><identifier>IDQ11295</identifier><issue-time-utc>2025-01-01T01:00:00Z</issue-time-utc></amoc>
        <forecast>\(areas)</forecast></product>
        """
        return try QueenslandForecast.parse(Data(xml.utf8), at: now)
    }

    private func station(_ id: String, _ name: String, district: String = "QLD_PW999") -> String {
        """
        <station wmo-id="99999" bom-id="\(id)" description="\(name)" forecast-district-id="\(district)" stn-name="\(name) AWS">
          <period time-utc="2025-01-01T01:50:00Z"><level>
            <element type="air_temperature" units="Celsius">26.4</element>
          </level></period>
        </station>
        """
    }

    private func observations(_ entries: String) throws -> [String: QueenslandLive.Station] {
        let xml = """
        <product><amoc><identifier>IDQ60920</identifier></amoc><observations>\(entries)</observations></product>
        """
        return try QueenslandObservationXML.parse(Data(xml.utf8), at: now)
    }

    @Test func discoversLocationsAndReusesOneDownloadAcrossTowns() throws {
        let places = try forecasts(area("QLD_PT001", "Brisbane", high: 29)
            + area("QLD_PT149", "Richmond", high: 34) + area("QLD_PT999", "Abbot Bay", high: 31)
            + area("NSW_PT123", "Another town", high: 19))
        let readings = try observations(station("991001", "Richmond Airport") + station("991002", "Brisbane")
            + station("991003", "Abbot Bay", district: "QLD_PW008"))
        let samples = try Sample.load().index
        var data = QueenslandLive.DashboardData()
        #expect(data.begin(at: now) == [.forecast, .observation])
        data.apply(.init(locations: places, stations: readings))
        let index = data.index(including: samples, selection: samples.restore("qld-brisbane"))
        #expect(index.towns.count == samples.towns.count + 1)
        #expect(index.search("Richmond").count == 2)
        let richmond = data.report(for: index.restore("qld-richmond"), at: now)
        #expect(richmond.forecast?.high == 34)
        #expect(richmond.observation?.station == "Richmond Airport AWS")
        #expect(richmond.observation?.measured == now - 600)
        let brisbane = data.report(for: index.restore("qld-brisbane"), at: now)
        #expect(brisbane.forecast?.high == 29 && brisbane.observation?.station == "Brisbane AWS")
        let extra = data.report(for: index.restore("QLD_PT999"), at: now)
        #expect(extra.forecast?.high == 31 && extra.observation == nil)
        #expect(extra.warningText == "Warnings unavailable")
        #expect(data.begin(at: now + 30).isEmpty)
        #expect(data.begin(at: now + 600) == [.observation])
        data.apply(.init(locations: nil, stations: readings.filter { $0.key == "991002" }))
        #expect(data.report(for: richmond.town, at: now + 600).observationStale)
        #expect(!data.report(for: brisbane.town, at: now + 600).observationStale)
    }

    @Test func partialForecastKeepsOnlyTheMissingTownsPreviousValuesStale() throws {
        let original = try forecasts(area("QLD_PT001", "Brisbane", high: 27)
            + area("QLD_PT999", "Abbot Bay", high: 31))
        var data = QueenslandLive.DashboardData()
        _ = data.begin(at: now)
        data.apply(.init(locations: original, stations: nil))
        let later = now + 4 * 3600
        #expect(data.begin(at: later).contains(.forecast))
        data.apply(.init(locations: try forecasts(area("QLD_PT001", "Brisbane", high: 28)), stations: nil))
        let brisbane = try #require(original["qld-brisbane"]?.town)
        let bay = try #require(original["QLD_PT999"]?.town)
        let updated = data.report(for: brisbane, at: later)
        let retained = data.report(for: bay, at: later)
        #expect(updated.forecast?.high == 28 && !updated.forecastStale)
        #expect(retained.forecast?.high == 31 && retained.forecastStale)
        #expect(data.report(for: bay, at: now + 12 * 3600).forecast == nil)
    }

    @Test func prefersExactStationAndProtectsCairnsStationIdentity() throws {
        let places = try forecasts(area("QLD_PT006", "Cairns", high: 29)
            + area("QLD_PT999", "Abbot Bay", high: 31))
        let readings = try observations(station("031011", "Cairns") + station("991001", "Abbot Bay Airport")
            + station("991002", "Abbot Bay"))
        var data = QueenslandLive.DashboardData()
        _ = data.begin(at: now)
        data.apply(.init(locations: places, stations: readings))
        let bay = try #require(places["QLD_PT999"]?.town)
        #expect(data.report(for: bay, at: now).observation?.station == "Abbot Bay AWS")
        // The synthetic station shares the BOM number but has a different WMO ID.
        let cairns = data.report(for: CairnsSample.town, at: now)
        #expect(cairns.forecast?.high == 29 && cairns.observation == nil)
    }

    @Test func rejectsDuplicateIDsAndAmbiguousMatches() throws {
        let place = area("QLD_PT999", "Abbot Bay", high: 30)
        #expect(throws: SampleError.invalidData) { try forecasts(place + place) }
        let first = station("991001", "Abbot Bay")
        #expect(throws: SampleError.invalidData) { try observations(first + first) }
        var data = QueenslandLive.DashboardData()
        _ = data.begin(at: now)
        data.apply(.init(locations: try forecasts(place),
                         stations: try observations(first + station("991002", "Abbot Bay"))))
        let town = try #require(data.locations["QLD_PT999"]?.town)
        #expect(data.report(for: town, at: now).observation == nil)
    }

    @Test func restoresSavedTownAndThrottlesEachProductAcrossRelaunch() throws {
        var data = QueenslandLive.DashboardData()
        let samples = try Sample.load().index
        let town = data.selectedTown(in: samples, savedID: "QLD_PT999", savedName: "Abbot Bay")
        #expect(data.index(including: samples, selection: town).restore(town.id) == town)
        #expect(town.label == "Abbot Bay, QLD")
        #expect(data.report(for: town, at: now).forecast == nil)
        data.restoreAttempts([.forecast: now - 100, .observation: now - 400], at: now)
        #expect(data.begin(at: now).isEmpty)
        #expect(data.nextStartupRequest == now + 200)
        #expect(!data.hasFailure)
        #expect(data.begin(at: now + 200) == [.observation])
        data.interrupt()
        #expect(data.begin(at: now + 500) == [.forecast])
    }
}
