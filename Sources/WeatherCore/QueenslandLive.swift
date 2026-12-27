import Foundation

enum QueenslandLive {
    enum Product: CaseIterable, Sendable {
        case forecast, observation

        func latestSlot(at now: Date) -> Date {
            let calendar = CairnsSample.town.calendar
            let day = calendar.startOfDay(for: now)
            let minutes = Int(now.timeIntervalSince(day) / 60)
            switch self {
            case .forecast:
                // Five minutes after the four routine Queensland Précis issues.
                let slots = [195, 545, 915, 1265]
                let offset = slots.last { $0 <= minutes } ?? (1265 - 1440)
                return day + Double(offset * 60)
            case .observation:
                // Two minutes after each ten-minute issue, including across midnight.
                let offset = ((minutes + 8) / 10) * 10 - 8
                return day + Double(offset * 60)
            }
        }
    }

    struct DashboardData {
        private static let minimumInterval: TimeInterval = 10 * 60
        private var attempts: [Product: Date] = [:]
        private var retryDelays: [Product: TimeInterval] = [:]
        private var inFlight: Set<Product> = []
        private var waitingForNetwork: Set<Product> = []
        private(set) var locations: [String: QueenslandForecast.Location] = [:]
        private var stations: [String: Station] = [:]
        private var missingStations: Set<String> = []
        private var missingForecasts: Set<String> = []
        private var latestIssue = Date.distantPast
        private var deferredUntil: [Product: Date] = [:]

        var nextStartupRequest: Date? { deferredUntil.values.min() }

        mutating func restoreAttempts(_ saved: [Product: Date], at now: Date) {
            for (product, date) in saved where date <= now && now.timeIntervalSince(date) < Self.minimumInterval {
                deferredUntil[product] = date + Self.minimumInterval
            }
        }

        func selectedTown(in samples: TownIndex, savedID: String, savedName: String) -> Town {
            if let location = locations[savedID] { return location.town }
            if savedID.hasPrefix("QLD_PT"), !savedName.isEmpty {
                return QueenslandForecast.town(id: savedID, name: savedName)
            }
            return samples.restore(savedID)
        }

        func index(including samples: TownIndex, selection: Town) -> TownIndex {
            var entries = Dictionary(uniqueKeysWithValues: samples.towns.map { ($0.id, $0) })
            for location in locations.values { entries[location.town.id] = location.town }
            entries[selection.id] = selection
            return (try? TownIndex(Array(entries.values))) ?? samples
        }

        var fetching: Bool { !inFlight.isEmpty }
        var hasFailure: Bool { !retryDelays.isEmpty || !waitingForNetwork.isEmpty }

        mutating func begin(at now: Date, connected: Bool = true) -> Set<Product> {
            guard !fetching else { return [] }
            let due = Set(Product.allCases.filter { product in
                if let deadline = deferredUntil[product] { return now >= deadline }
                guard let last = attempts[product] else { return true }
                let elapsed = now.timeIntervalSince(last)
                guard elapsed >= Self.minimumInterval else { return false }
                if product.latestSlot(at: now) > last { return true }
                return retryDelays[product].map { elapsed >= $0 } ?? false
            })
            guard connected else {
                // A missing network path on wake must not spend a download attempt.
                waitingForNetwork = due
                return []
            }
            inFlight = due
            for product in due {
                attempts[product] = now
                deferredUntil[product] = nil
            }
            return due
        }

        mutating func interrupt() {
            // The previous foreground task was cancelled before it could apply a result.
            if fetching { apply(Result(locations: nil, stations: nil)) }
        }

        mutating func apply(_ result: Result) {
            var failed = inFlight
            if inFlight.contains(.forecast), let incoming = result.locations,
               let issue = incoming.values.compactMap({ $0.days.first?.issued }).max(), issue >= latestIssue {
                missingForecasts = Set(locations.keys)
                for (id, location) in incoming {
                    if !location.days.isEmpty {
                        locations[id] = location
                        missingForecasts.remove(id)
                    } else if locations[id] == nil {
                        locations[id] = location
                    }
                }
                latestIssue = issue
                failed.remove(.forecast)
            }
            if inFlight.contains(.observation), let incoming = result.stations,
               incoming.values.contains(where: { $0.reading != nil }) {
                missingStations = Set(stations.keys)
                for (id, station) in incoming {
                    if let reading = station.reading,
                       reading.measured >= (stations[id]?.reading?.measured ?? .distantPast) {
                        stations[id] = station
                        missingStations.remove(id)
                    } else if stations[id] == nil {
                        stations[id] = station
                    }
                }
                failed.remove(.observation)
            }
            for product in inFlight {
                if failed.contains(product) {
                    let next = retryDelays[product].map { $0 * 2 } ?? Self.minimumInterval
                    retryDelays[product] = min(next, 3600)
                } else {
                    retryDelays[product] = nil
                }
            }
            waitingForNetwork.subtract(inFlight)
            inFlight.removeAll()
        }

        func report(for town: Town, at now: Date) -> Report {
            let location = locations[town.id]
            let today = location?.days.first { town.calendar.isDate($0.validDay, inSameDayAs: now) }
            let station = match(for: town, district: location?.district)
            var failures = waitingForNetwork.union(retryDelays.keys)
            if missingForecasts.contains(town.id) { failures.insert(.forecast) }
            if let station, missingStations.contains(station.id) { failures.insert(.observation) }
            return QueenslandLive.report(for: town, at: now, forecast: today,
                                         observation: station?.reading, failures: failures)
        }

        private func match(for town: Town, district: String?) -> Station? {
            guard town.state == "QLD" else { return nil }
            if town.id == "qld-cairns" {
                guard let station = stations["031011"], station.wmo == CairnsStation.id else { return nil }
                return station
            }
            guard let district, !district.isEmpty else { return nil }
            let candidates = stations.values.filter { $0.district == district }
            let exact = candidates.filter { $0.description.caseInsensitiveCompare(town.name) == .orderedSame }
            if !exact.isEmpty { return exact.count == 1 ? exact.first : nil }
            let suffixes = [" Airport", " Aero", " Aerodrome", " AWS", " Airport AWS", " Township"]
            let nearby = candidates.filter { station in
                suffixes.contains { station.description.caseInsensitiveCompare(town.name + $0) == .orderedSame }
            }
            return nearby.count == 1 ? nearby.first : nil
        }
    }

    struct Station {
        let id: String
        let wmo: String
        let description: String
        let district: String
        var reading: Observation?
    }

    struct Result {
        let locations: [String: QueenslandForecast.Location]?
        let stations: [String: Station]?
    }

    private static let forecastURL = URL(string: "ftp://ftp.bom.gov.au/anon/gen/fwo/IDQ11295.xml")!
    private static let observationURL = URL(string: "ftp://ftp.bom.gov.au/anon/gen/fwo/IDQ60920.xml")!

    static func fetch(_ requested: Set<Product>) async -> Result {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForResource = 15
        // BOM publishes these files on anonymous FTP. Foundation's FTP loader is deprecated.
        if #available(tvOS 18.4, macOS 15.4, *) { config.usesClassicLoadingMode = true }
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        async let forecastData = download(requested.contains(.forecast) ? forecastURL : nil, using: session)
        async let observationData = download(requested.contains(.observation) ? observationURL : nil, using: session)
        let (forecast, observation) = await (forecastData, observationData)
        let now = Date.now
        return Result(
            locations: forecast.flatMap { try? QueenslandForecast.parse($0, at: now) },
            stations: observation.flatMap { try? QueenslandObservationXML.parse($0, at: now) }
        )
    }

    private static func download(_ url: URL?, using session: URLSession) async -> Data? {
        guard let url, let (data, response) = try? await session.data(from: url),
              response.url == url, !data.isEmpty, data.count <= 2_000_000
        else { return nil }
        return data
    }

    static func report(for town: Town, at now: Date, forecast: Forecast?, observation: Observation?, failures: Set<Product> = []) -> Report {
        let today = forecast.flatMap {
            town.calendar.isDate($0.validDay, inSameDayAs: now) && $0.issued <= now ? $0 : nil
        }
        let reading = observation.flatMap { $0.measured <= now ? $0 : nil }
        return Report(town: town, forecast: today,
                      forecastStale: today.map { failures.contains(.forecast) || now.timeIntervalSince($0.issued) >= 8 * 3600 } ?? false,
                      observation: reading,
                      observationStale: reading.map { failures.contains(.observation) || now.timeIntervalSince($0.measured) >= 30 * 60 } ?? false,
                      warnings: [], warningsVerified: false)
    }
}

enum QueenslandObservationXML {
    static func parse(_ data: Data, at now: Date) throws -> [String: QueenslandLive.Station] {
        let document = Document(now: now)
        let parser = XMLParser(data: data)
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = document
        guard parser.parse(), parser.parserError == nil, document.product == "IDQ60920"
        else { throw SampleError.invalidData }
        return document.stations
    }

    private final class Document: NSObject, XMLParserDelegate {
        private let station = ["product", "observations", "station"]
        private let now: Date
        private let dates = ISO8601DateFormatter()
        private var path: [String] = []
        private var current: QueenslandLive.Station?
        private var stationName = ""
        private var time: Date?
        private var isTemperature = false
        private var text = ""
        var product: String?
        var stations: [String: QueenslandLive.Station] = [:]

        init(now: Date) { self.now = now }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String]) {
            path.append(name)
            if path == station {
                guard let id = attributes["bom-id"], !id.isEmpty,
                      let wmo = attributes["wmo-id"], !wmo.isEmpty,
                      let description = attributes["description"], !description.isEmpty,
                      let district = attributes["forecast-district-id"] else { return }
                if stations[id] != nil {
                    parser.abortParsing()
                    return
                }
                current = .init(id: id, wmo: wmo, description: description, district: district)
                let name = attributes["stn-name"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                stationName = name.isEmpty ? description : name.capitalized.replacingOccurrences(of: " Aws", with: " AWS")
            } else if current != nil && path == station + ["period"] {
                time = attributes["time-utc"].flatMap(dates.date(from:))
            } else if current != nil && path == station + ["period", "level", "element"] {
                isTemperature = attributes["type"] == "air_temperature" &&
                    ["Celsius", "C", "degC"].contains(attributes["units"] ?? "Celsius")
                text = ""
            } else if path == ["product", "amoc", "identifier"] {
                text = ""
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?,
                    qualifiedName: String?) {
            if path == station + ["period", "level", "element"], isTemperature {
                if let time, time <= now, time > (current?.reading?.measured ?? .distantPast),
                   let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)),
                   (-90...60).contains(value) {
                    current?.reading = Observation(source: "IDQ60920", station: stationName,
                                          measured: time, celsius: Int(value.rounded()))
                }
                isTemperature = false
            } else if path == ["product", "amoc", "identifier"] {
                product = text.trimmingCharacters(in: .whitespacesAndNewlines)
            } else if path == station {
                if let current { stations[current.id] = current }
                current = nil
            }
            path.removeLast()
        }
    }
}
