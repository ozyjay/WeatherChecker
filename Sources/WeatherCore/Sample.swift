import Foundation

enum SampleError: Error {
    case invalidIndex, invalidData
}

/// Offline fixture format. Ages are relative to each simulated publication.
struct Sample {
    private struct Day: Decodable {
        let summary: String
        let symbol: String
        let high: Int?
        let low: Int?
        let rain: Int?
        let ageMinutes: Int
    }

    private struct Reading: Decodable {
        let station: String
        let celsius: Int
        let ageMinutes: Int
    }

    private struct Alert: Decodable {
        let id: String
        let area: String
        let title: String
        let minutesRemaining: Int
    }

    private struct Document: Decodable {
        let towns: [Town]
        let days: [String: Day]
        let readings: [String: Reading]
        let coverage: Set<String>
        let complete: Bool
        let alerts: [Alert]
    }

    let index: TownIndex
    private let document: Document

    static func load() throws -> Sample {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "Sample", withExtension: "json") else {
            throw SampleError.invalidData
        }
        return try Sample(data: Data(contentsOf: url))
    }

    init(data: Data) throws {
        document = try JSONDecoder().decode(Document.self, from: data)
        guard !document.towns.isEmpty else { throw SampleError.invalidIndex }
        index = try TownIndex(document.towns + [CairnsSample.town])
        guard Set(document.days.keys).isSubset(of: document.towns.map(\.id)),
              document.days.values.allSatisfy({
                  $0.ageMinutes >= 0 && (0...100).contains($0.rain ?? 0)
              }),
              document.readings.values.allSatisfy({ $0.ageMinutes >= 0 && !$0.station.isEmpty })
        else { throw SampleError.invalidData }
    }

    func forecasts(at now: Date) -> [String: Forecast] {
        var forecasts = document.days.mapValues {
            Forecast(source: "sample-forecast", issued: now.addingTimeInterval(-60 * Double($0.ageMinutes)),
                     validDay: now, summary: $0.summary, symbol: $0.symbol,
                     high: $0.high, low: $0.low, rain: $0.rain)
        }
        if let day = CairnsSample.forecast {
            let offset = now.timeIntervalSince(CairnsSample.reference)
            forecasts[CairnsSample.town.id] = Forecast(
                source: day.source, issued: day.issued + offset, validDay: now,
                summary: day.summary, symbol: day.symbol, high: day.high, low: day.low, rain: day.rain
            )
        }
        return forecasts
    }

    func observations(at now: Date) -> [String: Observation] {
        var observations = document.readings.mapValues {
            Observation(source: "sample-observation", station: $0.station,
                        measured: now.addingTimeInterval(-60 * Double($0.ageMinutes)),
                        celsius: $0.celsius)
        }
        if let reading = CairnsSample.observation {
            let offset = now.timeIntervalSince(CairnsSample.reference)
            observations[CairnsStation.id] = Observation(
                source: reading.source, station: reading.station,
                measured: reading.measured + offset, celsius: reading.celsius
            )
        }
        return observations
    }

    func warningUpdate(at now: Date) -> WarningUpdate {
        WarningUpdate(source: "sample-warnings", issued: now, coverage: document.coverage,
                      complete: document.complete, warnings: document.alerts.map {
            Warning(id: $0.id, title: $0.title, area: $0.area,
                    expires: now.addingTimeInterval(60 * Double($0.minutesRemaining)))
        })
    }
}
