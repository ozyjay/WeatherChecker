import SwiftUI

struct WeatherView<Controls: View>: View {
    let report: Report
    let now: Date
    let ambient: Bool
    let offline: Bool
    let bomStatus: String?
    @ViewBuilder let controls: () -> Controls

    private let gold = Color(red: 1, green: 0.79, blue: 0.41)
    private let ink = Color(red: 0.04, green: 0.10, blue: 0.18)

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 20) {
                Label(bomStatus ?? (offline ? "Sample data · Offline" : "Sample data"),
                      systemImage: bomStatus == nil ? "flask.fill" : "antenna.radiowaves.left.and.right")
                    .font(.system(size: 27, weight: .semibold))
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .background(.white.opacity(0.15), in: Capsule())
                Spacer()
                Text(now, format: .dateTime.weekday(.wide).day().month(.wide))
                Text(now, format: .dateTime.hour().minute())
                    .fontWeight(.bold).monospacedDigit()
                Text(now, format: .dateTime.timeZone(.specificName(.short)))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .font(.system(size: 34))
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 4) {
                Text(report.town.label)
                    .font(.system(size: ambient ? 94 : 72, weight: .semibold))
                    .accessibilityIdentifier("town")
                if let reading = report.observation {
                    Text("\(reading.celsius)°")
                        .font(.system(size: ambient ? 246 : 175, weight: .medium, design: .rounded))
                        .tracking(-6)
                        .padding(.vertical, -16)
                    HStack(spacing: 14) {
                        if report.observationStale {
                            Text("Stale").bold().foregroundStyle(gold)
                        }
                        Text("\(reading.station) station")
                        Text("·")
                        Text(reading.measured, format: .dateTime.day().month().hour().minute())
                    }
                } else {
                    Text("Observation unavailable").padding(.vertical, 35)
                }
            }
            .font(.system(size: ambient ? 40 : 34))
            .shadow(color: .black.opacity(0.35), radius: 10)
            Spacer(minLength: 0)
            if !ambient {
                forecastPanel
            } else if let day = report.forecast {
                Text("\(report.forecastStale ? "Stale forecast" : "Today") · \(day.summary)")
                    .font(.system(size: 48, weight: .medium))
            } else {
                Text("Forecast unavailable")
            }
            warningBanner
            HStack {
                controls()
                Spacer()
                Text("°C   ·   Local time")
                    .foregroundStyle(.white.opacity(0.75))
                    .font(.system(size: 28))
            }
            .padding(.top, 12)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 25)
        .environment(\.timeZone, report.town.calendar.timeZone)
        .environment(\.locale, Locale(identifier: "en_AU"))
    }

    private var forecastPanel: some View {
        HStack(spacing: 30) {
            if let day = report.forecast {
                Image(systemName: day.symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 68))
                metric(report.forecastStale ? "Stale forecast" : "Today", day.summary)
                Spacer()
                metric("High", day.high.map { "\($0)°" } ?? "Unavailable")
                Spacer()
                metric("Low", day.low.map { "\($0)°" } ?? "Unavailable")
                Spacer()
                metric("Rain chance", day.rain.map { "\($0)%" } ?? "Unavailable")
            } else {
                metric("Today", "Forecast unavailable")
                Spacer()
            }
        }
        .padding(.horizontal, 46).padding(.vertical, 26)
        .background(ink.opacity(0.80), in: RoundedRectangle(cornerRadius: 32))
        .overlay(RoundedRectangle(cornerRadius: 32).stroke(.white.opacity(0.17)))
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 29)).foregroundStyle(.white.opacity(0.8))
            Text(value).font(.system(size: 46, weight: .semibold)).minimumScaleFactor(0.75)
        }
    }

    private var warningBanner: some View {
        let clear = report.warningsVerified && report.warnings.isEmpty
        return Label(report.warningText, systemImage: clear ? "checkmark.circle" : "exclamationmark.triangle.fill")
            .font(.system(size: ambient ? 42 : 35, weight: .semibold))
            .padding(.horizontal, 34).padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(clear ? .white : ink)
            .background(clear ? .white.opacity(0.12) : gold, in: RoundedRectangle(cornerRadius: 24))
            .accessibilityIdentifier("warnings")
    }
}
