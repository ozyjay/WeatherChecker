import Foundation

enum CairnsStation {
    static let id = "94287"

    private struct Document: Decodable {
        let observations: Records
        struct Records: Decodable { let data: [Reading] }
        struct Reading: Decodable {
            let wmo: Int
            let aifstime_utc: String
            let air_temp: Double?
        }
    }

    static func parse(_ data: Data, at now: Date) throws -> Observation? {
        let document = try JSONDecoder().decode(Document.self, from: data)
        let timestamps = DateFormatter()
        timestamps.locale = Locale(identifier: "en_US_POSIX")
        timestamps.timeZone = TimeZone(secondsFromGMT: 0)
        timestamps.dateFormat = "yyyyMMddHHmmss"
        return document.observations.data.compactMap { record -> Observation? in
            guard record.wmo == 94287,
                  let measured = timestamps.date(from: record.aifstime_utc),
                  timestamps.string(from: measured) == record.aifstime_utc, measured <= now,
                  let temperature = record.air_temp, (-90...60).contains(temperature)
            else { return nil }
            return Observation(source: "IDQ60801.94287", station: "Cairns Aero",
                               measured: measured, celsius: Int(temperature.rounded()))
        }.max { $0.measured < $1.measured }
    }
}

enum CairnsForecast {
    static func parseDays(_ data: Data, at now: Date) throws -> [Forecast] {
        try QueenslandForecast.parse(data, at: now, sample: true)["SAMPLE_CAIRNS"]?.days ?? []
    }

    static func parse(_ data: Data, at now: Date) throws -> Forecast? {
        try parseDays(data, at: now).first {
            CairnsSample.town.calendar.isDate($0.validDay, inSameDayAs: now)
        }
    }
}

enum CairnsSample {
    static let town = Town(id: "qld-cairns", name: "Cairns", state: "QLD", zone: "Australia/Brisbane",
                           stationID: CairnsStation.id, areas: [])
    static let reference = Date(timeIntervalSince1970: 1_735_696_800) // 1 January 2025, noon AEST.

    static func data(_ resource: String, extension ext: String) throws -> Data {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: resource, withExtension: ext) else {
            throw SampleError.invalidData
        }
        return try Data(contentsOf: url)
    }

    // Parse the dated fixtures once. Shift their ages on each simulated refresh.
    static let forecast = try? CairnsForecast.parse(data("CairnsForecastSample", extension: "xml"), at: reference)
    static let observation = try? CairnsStation.parse(data("CairnsStationSample", extension: "json"), at: reference)
}
