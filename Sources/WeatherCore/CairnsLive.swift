import Foundation

enum CairnsLive {
    private static let forecastURL = URL(string: "ftp://ftp.bom.gov.au/anon/gen/fwo/IDQ11295.xml")!
    private static let observationURL = URL(string: "ftp://ftp.bom.gov.au/anon/gen/fwo/IDQ60920.xml")!
    static let refreshInterval: TimeInterval = 10 * 60

    static func fetch() async -> (Forecast?, Observation?) {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForResource = 15
        // BOM publishes these files on anonymous FTP. Foundation's FTP loader is deprecated.
        if #available(tvOS 18.4, macOS 15.4, *) { config.usesClassicLoadingMode = true }
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        async let forecastData = download(forecastURL, using: session)
        async let observationData = download(observationURL, using: session)
        let (forecast, observation) = await (forecastData, observationData)
        let now = Date.now
        return (
            forecast.flatMap { try? CairnsForecast.parse($0, at: now, areaCode: "QLD_PT006") },
            observation.flatMap { try? CairnsObservationXML.parse($0, at: now) }
        )
    }

    private static func download(_ url: URL, using session: URLSession) async -> Data? {
        guard let (data, response) = try? await session.data(from: url),
              response.url == url, !data.isEmpty, data.count <= 2_000_000
        else { return nil }
        return data
    }

    static func report(at now: Date, forecast: Forecast?, observation: Observation?) -> Report {
        let today = forecast.flatMap {
            CairnsSample.town.calendar.isDate($0.validDay, inSameDayAs: now) && $0.issued <= now ? $0 : nil
        }
        let reading = observation.flatMap { $0.measured <= now ? $0 : nil }
        return Report(town: CairnsSample.town, forecast: today,
                      forecastStale: today.map { now.timeIntervalSince($0.issued) >= 8 * 3600 } ?? false,
                      observation: reading,
                      observationStale: reading.map { now.timeIntervalSince($0.measured) >= 30 * 60 } ?? false,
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
