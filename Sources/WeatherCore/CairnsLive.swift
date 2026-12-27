import Foundation

enum CairnsLive {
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
        private var days: [Forecast] = []
        private var observation: Observation?

        var fetching: Bool { !inFlight.isEmpty }
        var hasFailure: Bool { !retryDelays.isEmpty || !waitingForNetwork.isEmpty }

        mutating func begin(at now: Date, connected: Bool = true) -> Set<Product> {
            guard !fetching else { return [] }
            let due = Set(Product.allCases.filter { product in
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
            for product in due { attempts[product] = now }
            return due
        }

        mutating func interrupt() {
            // The previous foreground task was cancelled before it could apply a result.
            if fetching { apply(Result(days: nil, observation: nil)) }
        }

        mutating func apply(_ result: Result) {
            var failed = inFlight
            if inFlight.contains(.forecast) {
                if let incoming = result.days, let first = incoming.first,
                   first.issued >= (days.first?.issued ?? .distantPast) {
                    days = incoming
                    failed.remove(.forecast)
                }
            }
            if inFlight.contains(.observation) {
                if let reading = result.observation,
                   reading.measured >= (observation?.measured ?? .distantPast) {
                    observation = reading
                    failed.remove(.observation)
                }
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

        func report(at now: Date) -> Report {
            let today = days.first { CairnsSample.town.calendar.isDate($0.validDay, inSameDayAs: now) }
            let failures = waitingForNetwork.union(retryDelays.keys)
            return CairnsLive.report(at: now, forecast: today, observation: observation, failures: failures)
        }
    }

    struct Result {
        let days: [Forecast]?
        let observation: Observation?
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
            days: forecast.flatMap { try? CairnsForecast.parseDays($0, at: now, areaCode: "QLD_PT006") },
            observation: observation.flatMap { try? CairnsObservationXML.parse($0, at: now) }
        )
    }

    private static func download(_ url: URL?, using session: URLSession) async -> Data? {
        guard let url, let (data, response) = try? await session.data(from: url),
              response.url == url, !data.isEmpty, data.count <= 2_000_000
        else { return nil }
        return data
    }

    static func report(at now: Date, forecast: Forecast?, observation: Observation?, failures: Set<Product> = []) -> Report {
        let today = forecast.flatMap {
            CairnsSample.town.calendar.isDate($0.validDay, inSameDayAs: now) && $0.issued <= now ? $0 : nil
        }
        let reading = observation.flatMap { $0.measured <= now ? $0 : nil }
        return Report(town: CairnsSample.town, forecast: today,
                      forecastStale: today.map { failures.contains(.forecast) || now.timeIntervalSince($0.issued) >= 8 * 3600 } ?? false,
                      observation: reading,
                      observationStale: reading.map { failures.contains(.observation) || now.timeIntervalSince($0.measured) >= 30 * 60 } ?? false,
                      warnings: [], warningsVerified: false)
    }
}

enum CairnsObservationXML {
    static func parse(_ data: Data, at now: Date) throws -> Observation? {
        let document = Document(now: now)
        let parser = XMLParser(data: data)
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = document
        guard parser.parse(), parser.parserError == nil, document.product == "IDQ60920"
        else { throw SampleError.invalidData }
        return document.reading
    }

    private final class Document: NSObject, XMLParserDelegate {
        private let station = ["product", "observations", "station"]
        private let now: Date
        private let dates = ISO8601DateFormatter()
        private var path: [String] = []
        private var isCairns = false
        private var time: Date?
        private var isTemperature = false
        private var text = ""
        var product: String?
        var reading: Observation?

        init(now: Date) { self.now = now }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String]) {
            path.append(name)
            if path == station {
                isCairns = attributes["wmo-id"] == CairnsStation.id && attributes["bom-id"] == "031011"
            } else if isCairns && path == station + ["period"] {
                time = attributes["time-utc"].flatMap(dates.date(from:))
            } else if isCairns && path == station + ["period", "level", "element"] {
                isTemperature = attributes["type"] == "air_temperature"
                text = ""
            } else if path == ["product", "amoc", "identifier"] {
                text = ""
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?,
                    qualifiedName: String?) {
            if path == station + ["period", "level", "element"], isTemperature {
                if let time, time <= now, time > (reading?.measured ?? .distantPast),
                   let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)),
                   (-90...60).contains(value) {
                    reading = Observation(source: "IDQ60920", station: "Cairns Aero",
                                          measured: time, celsius: Int(value.rounded()))
                }
                isTemperature = false
            } else if path == ["product", "amoc", "identifier"] {
                product = text.trimmingCharacters(in: .whitespacesAndNewlines)
            } else if path == station {
                isCairns = false
            }
            path.removeLast()
        }
    }
}
