import Foundation
import Testing
@testable import WeatherCore

struct CairnsTests {
    @Test func schedulesIndependentUpdatesAndSkipsMissedSlots() {
        var dashboard = CairnsLive.DashboardData()
        let noon = CairnsSample.reference
        #expect(dashboard.begin(at: noon) == [.forecast, .observation])
        #expect(dashboard.begin(at: noon + 599).isEmpty)
        #expect(dashboard.begin(at: noon + 12 * 60) == [.observation])
        let wake = noon + (3 * 60 + 15) * 60
        #expect(dashboard.begin(at: wake) == [.forecast, .observation])
        #expect(dashboard.begin(at: wake).isEmpty)
        #expect(dashboard.begin(at: wake + 10 * 60) == [.observation])
    }

    @Test func keepsLastReadingThroughOutageAndUsesNextDaysForecast() throws {
        let noon = CairnsSample.reference
        let xml = try CairnsSample.data("CairnsForecastSample", extension: "xml")
        let days = try CairnsForecast.parseDays(xml, at: noon, areaCode: nil)
        var dashboard = CairnsLive.DashboardData()
        let reading = Observation(source: "test", station: "Cairns Aero", measured: noon, celsius: 28)
        dashboard.apply(.init(days: days, observation: reading), requested: [.forecast, .observation])
        #expect(!dashboard.report(at: noon).observationStale)
        dashboard.apply(.init(days: nil, observation: nil), requested: [.observation])
        #expect(dashboard.hasFailure)
        #expect(dashboard.report(at: noon + 600).observationStale)
        #expect(!dashboard.report(at: noon + 600).forecastStale)
        #expect(dashboard.report(at: noon + 600).observation?.celsius == 28)
        #expect(dashboard.report(at: noon + 12 * 3600).forecast?.high == 33)
        let recovery = Observation(source: "test", station: "Cairns Aero", measured: noon + 1200, celsius: 30)
        dashboard.apply(.init(days: nil, observation: recovery), requested: [.observation])
        #expect(!dashboard.hasFailure && !dashboard.report(at: noon + 1200).observationStale)
        #expect(dashboard.report(at: noon + 1200).warningText == "Warnings unavailable")
    }

    @Test func liveXMLSelectsCairnsAeroAndAgesIndependently() throws {
        let station = """
        <product><amoc><identifier>IDQ60920</identifier></amoc><observations>
          <station wmo-id="94288" bom-id="031222"><period time-utc="2025-01-01T01:59:00+00:00">
            <level><element type="air_temperature">35</element></level>
          </period></station>
          <station wmo-id="94287" bom-id="031011"><period time-utc="2025-01-01T01:50:00+00:00">
            <level><element type="air_temperature">28.3</element></level>
          </period></station>
        </observations></product>
        """
        let now = CairnsSample.reference
        let observation = try #require(try CairnsObservationXML.parse(Data(station.utf8), at: now))
        #expect(observation.celsius == 28 && observation.measured == now - 600)
        #expect(observation.source == "IDQ60920")
        let report = CairnsLive.report(at: now + 1200, forecast: nil, observation: observation)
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
