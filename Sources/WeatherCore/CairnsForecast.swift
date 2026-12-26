import Foundation

enum CairnsForecast {
    static func parse(_ data: Data, at now: Date, areaCode: String? = nil) throws -> Forecast? {
        try parseDays(data, at: now, areaCode: areaCode).first {
            CairnsSample.town.calendar.isDate($0.validDay, inSameDayAs: now)
        }
    }

    static func parseDays(_ data: Data, at now: Date, areaCode: String?) throws -> [Forecast] {
        let document = Document(areaCode: areaCode)
        let parser = XMLParser(data: data)
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = document
        guard parser.parse(), parser.parserError == nil,
              document.metadata["identifier"] == "IDQ11295",
              let issue = document.metadata["issue-time-utc"],
              let issued = ISO8601DateFormatter().date(from: issue)
        else { throw SampleError.invalidData }

        guard issued <= now else { return [] }
        let dates = ISO8601DateFormatter()
        let calendar = CairnsSample.town.calendar
        var seen: Set<Date> = []
        return try document.days.compactMap { day in
            guard let start = dates.date(from: day.start) else { return nil }
            guard seen.insert(calendar.startOfDay(for: start)).inserted else { throw SampleError.invalidData }
            return forecast(for: day, issued: issued, start: start, sample: areaCode == nil)
        }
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

    private struct Day {
        let start: String
        var fields: [String: String] = [:]
    }

    private final class Document: NSObject, XMLParserDelegate {
        private let areaPath = ["product", "forecast", "area"]
        private let areaCode: String?
        private var path: [String] = []
        private var isCairns = false
        private var day: Day?
        private var field: String?
        private var text = ""
        var metadata: [String: String] = [:]
        var days: [Day] = []

        init(areaCode: String?) { self.areaCode = areaCode }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String]) {
            path.append(name)
            if path == areaPath {
                isCairns = (areaCode == nil || attributes["aac"] == areaCode) &&
                    attributes["type"] == "location" &&
                    attributes["description"]?.caseInsensitiveCompare("Cairns") == .orderedSame
            } else if isCairns && path == areaPath + ["forecast-period"],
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
                days.append(day)
                self.day = nil
            } else if path == areaPath {
                isCairns = false
            } else if path == ["product", "amoc", "identifier"] ||
                        path == ["product", "amoc", "issue-time-utc"] {
                metadata[name] = text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            path.removeLast()
        }
    }
}
