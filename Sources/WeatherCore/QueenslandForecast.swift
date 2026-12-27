import Foundation

enum QueenslandForecast {
    struct Location {
        let town: Town
        let district: String?
        let days: [Forecast]
    }

    // Keep existing selections and sample IDs when the live catalogue arrives.
    static let legacyIDs = ["QLD_PT001": "qld-brisbane", "QLD_PT006": "qld-cairns", "QLD_PT149": "qld-richmond"]

    static func town(id: String, name: String) -> Town {
        Town(id: id, name: name, state: "QLD", zone: "Australia/Brisbane", stationID: nil, areas: [])
    }

    static func parse(_ data: Data, at now: Date, sample: Bool = false) throws -> [String: Location] {
        let document = Document()
        let parser = XMLParser(data: data)
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = document
        guard parser.parse(), parser.parserError == nil,
              document.metadata["identifier"] == "IDQ11295",
              let issue = document.metadata["issue-time-utc"],
              let issued = ISO8601DateFormatter().date(from: issue)
        else { throw SampleError.invalidData }

        guard issued <= now else { return [:] }
        let dates = ISO8601DateFormatter()
        let calendar = CairnsSample.town.calendar
        var locations: [String: Location] = [:]
        for area in document.areas {
            guard sample || area.code.hasPrefix("QLD_PT") else { continue }
            let id = legacyIDs[area.code] ?? area.code
            guard locations[id] == nil else { throw SampleError.invalidData }
            var seen: Set<Date> = []
            let days = try area.days.compactMap { day -> Forecast? in
                guard let start = dates.date(from: day.start) else { return nil }
                guard seen.insert(calendar.startOfDay(for: start)).inserted else { throw SampleError.invalidData }
                return forecast(for: day, issued: issued, start: start, sample: sample)
            }
            locations[id] = Location(town: town(id: id, name: area.name), district: area.district, days: days)
        }
        return locations
    }

    private static func forecast(for day: Day, issued: Date, start: Date, sample: Bool) -> Forecast? {
        let summary = day.fields["precis"] ?? ""
        let high = day.fields["air_temperature_maximum"].flatMap(Int.init)
        let low = day.fields["air_temperature_minimum"].flatMap(Int.init)
        let rain = day.fields["probability_of_precipitation"].flatMap { value -> Int? in
            guard value.hasSuffix("%"), let percent = Int(value.dropLast()),
                  (0...100).contains(percent) else { return nil }
            return percent
        }
        guard !summary.isEmpty || high != nil || low != nil || rain != nil else { return nil }
        return Forecast(source: "IDQ11295", issued: issued, validDay: start,
                        summary: summary.isEmpty ? "Summary unavailable" : summary,
                        symbol: sample ? "cloud.sun" : "thermometer.medium",
                        high: high, low: low, rain: rain)
    }

    private struct Area {
        let code: String
        let name: String
        let district: String?
        var days: [Day] = []
    }

    private struct Day {
        let start: String
        var fields: [String: String] = [:]
    }

    private final class Document: NSObject, XMLParserDelegate {
        private let areaPath = ["product", "forecast", "area"]
        private var area: Area?
        private var path: [String] = []
        private var day: Day?
        private var field: String?
        private var text = ""
        var metadata: [String: String] = [:]
        var areas: [Area] = []

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String]) {
            path.append(name)
            if path == areaPath, attributes["type"] == "location",
               let code = attributes["aac"], !code.isEmpty,
               let name = attributes["description"]?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                area = Area(code: code, name: name, district: attributes["parent-aac"])
            } else if area != nil && path == areaPath + ["forecast-period"],
                      let start = attributes["start-time-local"] {
                day = Day(start: start)
            } else if day != nil && (path == areaPath + ["forecast-period", "element"] ||
                                    path == areaPath + ["forecast-period", "text"]) {
                field = attributes["type"]
                text = ""
            } else if path == ["product", "amoc", "identifier"] ||
                        path == ["product", "amoc", "issue-time-utc"] {
                text = ""
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?,
                    qualifiedName: String?) {
            if let field, path == areaPath + ["forecast-period", name],
               name == "element" || name == "text" {
                day?.fields[field] = text.trimmingCharacters(in: .whitespacesAndNewlines)
                self.field = nil
            } else if path == areaPath + ["forecast-period"], let day {
                area?.days.append(day)
                self.day = nil
            } else if path == areaPath {
                if let area { areas.append(area) }
                area = nil
            } else if path == ["product", "amoc", "identifier"] ||
                        path == ["product", "amoc", "issue-time-utc"] {
                metadata[name] = text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            path.removeLast()
        }
    }
}
