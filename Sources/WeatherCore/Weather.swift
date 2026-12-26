import Foundation

struct Town: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let state: String
    let zone: String
    let stationID: String?
    let areas: Set<String>

    var label: String { "\(name), \(state)" }

    var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: zone)! // Validated when building the index.
        return result
    }
}

struct TownIndex {
    let towns: [Town]

    init(_ entries: [Town]) throws {
        guard !entries.isEmpty, Set(entries.map(\.id)).count == entries.count,
              entries.allSatisfy({
                  !$0.id.isEmpty && !$0.name.isEmpty && !$0.state.isEmpty &&
                  TimeZone(identifier: $0.zone) != nil
              }) else { throw SampleError.invalidIndex }
        towns = entries.sorted { $0.label < $1.label }
    }

    var idsByState: [String: Set<String>] {
        Dictionary(grouping: towns, by: \.state).mapValues { Set($0.map(\.id)) }
    }

    func search(_ query: String) -> [Town] {
        let words = query.split { $0.isWhitespace || $0 == "," }
        return towns.filter { town in
            words.allSatisfy { town.label.localizedStandardContains(String($0)) }
        }
    }

    func restore(_ id: String) -> Town {
        towns.first { $0.id == id } ?? towns[0]
    }
}

struct Forecast {
    let source: String
    let issued: Date
    let validDay: Date
    let summary: String
    let symbol: String
    let high: Int?
    let low: Int?
    let rain: Int?
}

struct Observation {
    let source: String
    let station: String
    let measured: Date
    let celsius: Int
}

struct Warning: Identifiable {
    let id: String
    let title: String
    let area: String
    let expires: Date
}

struct WarningUpdate {
    let source: String
    let issued: Date
    let coverage: Set<String>
    let complete: Bool
    let warnings: [Warning]
}

struct Report {
    let town: Town
    let forecast: Forecast?
    let forecastStale: Bool
    let observation: Observation?
    let observationStale: Bool
    let warnings: [Warning]
    let warningsVerified: Bool

    var warningText: String {
        if warnings.isEmpty {
            return warningsVerified ? "No active warnings" : "Warnings unavailable"
        }
        let titles = warnings.map(\.title).joined(separator: "  •  ")
        return warningsVerified ? titles : "Update unavailable · Last known: \(titles)"
    }
}

struct WeatherStore {
    // These limits belong only to the simulated products.
    static let observationLifetime: TimeInterval = 30 * 60
    static let forecastLifetime: TimeInterval = 12 * 3600
    static let warningLifetime: TimeInterval = 5 * 60

    var forecasts: [String: Forecast] = [:]
    var observations: [String: Observation] = [:]
    private(set) var offline = true
    private(set) var update: WarningUpdate?
    private var latestIssue = Date.distantPast
    private var known: [Warning] = []

    mutating func failRefresh() {
        offline = true
    }

    mutating func receive(_ incoming: WarningUpdate, at now: Date) {
        guard incoming.issued <= now, incoming.issued >= latestIssue,
              now.timeIntervalSince(incoming.issued) < Self.warningLifetime,
              Set(incoming.warnings.map(\.id)).count == incoming.warnings.count,
              incoming.warnings.allSatisfy({
                  !$0.id.isEmpty && !$0.title.isEmpty && !$0.area.isEmpty &&
                  $0.expires > incoming.issued && incoming.coverage.contains($0.area)
              }) else {
            update = nil
            return
        }
        update = incoming
        latestIssue = incoming.issued
        // Only a complete snapshot may clear an area. Keep other known alerts until expiry.
        known.removeAll {
            existing in
            existing.expires <= now ||
            incoming.warnings.contains { $0.id == existing.id && $0.area == existing.area } ||
            (incoming.complete && incoming.coverage.contains(existing.area))
        }
        known += incoming.warnings
    }

    mutating func refresh(from sample: Sample, at now: Date) {
        offline = false
        forecasts = sample.forecasts(at: now)
        observations = sample.observations(at: now)
        receive(sample.warningUpdate(at: now), at: now)
    }

    func report(for town: Town, at now: Date) -> Report {
        let forecast = forecasts[town.id].flatMap {
            $0.issued <= now && town.calendar.isDate($0.validDay, inSameDayAs: now) ? $0 : nil
        }
        let observation = town.stationID.flatMap { observations[$0] }.flatMap {
            $0.measured <= now ? $0 : nil
        }
        let verified = update.map {
            !offline && $0.complete && !town.areas.isEmpty && !town.areas.contains("") &&
            town.areas.isSubset(of: $0.coverage) && $0.issued <= now &&
            now.timeIntervalSince($0.issued) < Self.warningLifetime
        } ?? false

        return Report(
            town: town, forecast: forecast,
            forecastStale: forecast.map { offline || now.timeIntervalSince($0.issued) >= Self.forecastLifetime } ?? false,
            observation: observation,
            observationStale: observation.map { offline || now.timeIntervalSince($0.measured) >= Self.observationLifetime } ?? false,
            warnings: known.filter { town.areas.contains($0.area) && now < $0.expires },
            warningsVerified: verified
        )
    }
}
