import Network
import SwiftUI

@main
struct WeatherCheckerApp: App {
    private let sample = try? Sample.load()

    private let preferences: UserDefaults = {
        let process = ProcessInfo.processInfo
        if let suite = process.environment["WEATHER_TEST_SUITE"] {
            return UserDefaults(suiteName: suite)!
        }
        if process.arguments.contains("-simulateReconnect") {
            return UserDefaults(suiteName: "WeatherChecker.Simulation")!
        }
        return .standard
    }()

    var body: some Scene {
        WindowGroup {
            if let sample {
                Dashboard(sample: sample).defaultAppStorage(preferences)
            } else {
                ContentUnavailableView("Sample data unavailable", systemImage: "cloud.slash",
                                       description: Text("Forecast, observation and warnings unavailable"))
            }
        }
    }
}

struct Dashboard: View {
    let sample: Sample
    @AppStorage("townID") private var townID = "qld-brisbane"
    @Environment(\.scenePhase) private var phase
    @FocusState private var focus: DisplaySession.Control?
    @State private var session = DisplaySession()
    @State private var store = WeatherStore()
    @State private var now = Date.now
    @State private var cycle = 0
    private enum UpdateMode: String { case sample, enabled, paused }
    @AppStorage("queenslandUpdates") private var mode = UpdateMode.sample
    @AppStorage("selectedTownName") private var savedName = ""
    @AppStorage("forecastAttempt") private var forecastAttempt = 0.0
    @AppStorage("observationAttempt") private var observationAttempt = 0.0
    @State private var restoredAttempts = false
    @State private var networkAvailable: Bool?
    @State private var liveData = QueenslandLive.DashboardData()
    @State private var simulatedAttempts = 0

    private let arguments = ProcessInfo.processInfo.arguments
    private var fast: Bool { arguments.contains("-fast") }
    private var simulateReconnect: Bool { arguments.contains("-simulateReconnect") }
    private var simulateRetry: Bool { simulateReconnect && arguments.contains("-simulateRetry") }
    private var simulation: Simulation {
        if arguments.contains("-offline") { return .offline }
        return arguments.contains("-outage") ? .outage : .standard
    }

    var body: some View {
        let town = liveData.selectedTown(in: sample.index, savedID: townID, savedName: savedName)
        let isQueensland = town.state == "QLD"
        let live = isQueensland && mode != .sample
        let activeUpdates = isQueensland && mode == .enabled && phase == .active && session.screen != .picker
        let report = live ? liveData.report(for: town, at: now)
                          : store.report(for: town, at: now)
        ZStack {
            Landscape().ignoresSafeArea()
            if session.screen == .picker {
                let index = liveData.index(including: sample.index, selection: town)
                TownPicker(index: index, selection: town.id, catalogueLoaded: !liveData.locations.isEmpty, updatesEnabled: mode == .enabled) { selection in
                    if let selection {
                        savedName = selection.name
                        townID = selection.id
                    }
                    session.show(.glance)
                }
            } else {
                WeatherView(report: report, now: now, ambient: session.screen == .ambient,
                            offline: store.offline,
                            bomStatus: live ? bomStatus : nil) {
                    controls(canFetch: isQueensland)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: session.screen, initial: true) {
            focus = session.screen == .picker ? nil : session.focus
        }
        .onChange(of: focus) {
            if session.screen == .glance { session.interact() }
        }
        .task(id: activeUpdates) {
            guard !Task.isCancelled else { return }
            networkAvailable = nil
            guard activeUpdates else { return }
            if simulateReconnect {
                networkAvailable = false
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                networkAvailable = true
                return
            }
            for await path in NWPathMonitor() {
                guard !Task.isCancelled else { return }
                networkAvailable = path.status != .unsatisfied
            }
        }
        .task(id: activeUpdates ? networkAvailable : nil) {
            guard !Task.isCancelled else { return }
            liveData.interrupt()
            guard activeUpdates, let networkAvailable else { return }
            if !restoredAttempts && !simulateReconnect {
                liveData.restoreAttempts([.forecast: Date(timeIntervalSince1970: forecastAttempt),
                                          .observation: Date(timeIntervalSince1970: observationAttempt)], at: .now)
                restoredAttempts = true
            }
            while !Task.isCancelled {
                let scheduleTime = Date.now + (simulateRetry ? Double(min(simulatedAttempts, 2)) * 600 : 0)
                let requested = liveData.begin(at: scheduleTime, connected: networkAvailable)
                if !requested.isEmpty {
                    if !simulateReconnect {
                        if requested.contains(.forecast) { forecastAttempt = scheduleTime.timeIntervalSince1970 }
                        if requested.contains(.observation) { observationAttempt = scheduleTime.timeIntervalSince1970 }
                    }
                    let result = await fetchUpdates(requested)
                    guard !Task.isCancelled else { return }
                    now = .now
                    liveData.apply(result)
                    if simulateRetry { simulatedAttempts += 1 }
                }
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
        .task(id: phase) {
            guard phase == .active else { return }
            session.interact()
            var nextRefresh = Date.distantPast
            while !Task.isCancelled {
                now = .now
                if now >= nextRefresh {
                    simulation.refresh(&store, sample: sample, cycle: cycle, now: now)
                    cycle += 1
                    nextRefresh = now.addingTimeInterval(fast ? 10 : 60)
                }
                session.tick(at: now, idleSeconds: fast ? 5 : 60)
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
    }

    @ViewBuilder private func controls(canFetch: Bool) -> some View {
        if session.screen == .ambient {
            Button("Return to forecast") { session.interact() }
                .focused($focus, equals: .resume)
                .accessibilityIdentifier("resume")
                .onMoveCommand { _ in session.interact() }
                .onPlayPauseCommand { session.interact() }
                .onExitCommand { session.interact() }
        } else {
            HStack(spacing: 42) {
                Button { session.show(.picker) } label: {
                    Label("Change location", systemImage: "magnifyingglass")
                }
                .focused($focus, equals: .location)
                .accessibilityIdentifier("location")
                Button { session.show(.ambient) } label: {
                    Label("Ambient", systemImage: "moon.stars")
                }
                .focused($focus, equals: .ambient)
                .accessibilityIdentifier("ambient")
                if canFetch {
                    Button(mode == .enabled ? "Pause BOM updates" : "Start BOM updates") {
                        session.interact()
                        mode = mode == .enabled ? .paused : .enabled
                    }
                    .focused($focus, equals: .live)
                    .accessibilityIdentifier("fetch-bom")
                }
            }
            .onMoveCommand { direction in
                session.interact()
                if !canFetch {
                    if direction == .right { focus = .ambient }
                    if direction == .left { focus = .location }
                }
            }
            .onPlayPauseCommand { session.show(.ambient) }
        }
    }

    private func fetchUpdates(_ requested: Set<QueenslandLive.Product>) async -> QueenslandLive.Result {
        guard simulateReconnect else { return await QueenslandLive.fetch(requested) }
        let now = Date.now
        let forecasts = sample.forecasts(at: now)
        let observations = sample.observations(at: now)
        var locations: [String: QueenslandForecast.Location] = [:]
        var stations: [String: QueenslandLive.Station] = [:]
        for town in sample.index.towns where town.state == "QLD" {
            guard let day = forecasts[town.id], let wmo = town.stationID, let reading = observations[wmo] else { continue }
            locations[town.id] = .init(town: town, district: "sample", days: [day])
            let id = town.id == "qld-cairns" ? "031011" : wmo
            stations[id] = .init(id: id, wmo: wmo, description: town.name, district: "sample", reading: reading)
        }
        let extra = QueenslandForecast.town(id: "QLD_PT999", name: "Abbot Bay")
        if let day = forecasts["qld-brisbane"] {
            locations[extra.id] = .init(town: extra, district: "sample", days: [day])
        }
        stations["synthetic"] = .init(id: "synthetic", wmo: "sample", description: extra.name, district: "sample",
            reading: Observation(source: "sample", station: "Abbot Bay Airport", measured: now - 300, celsius: 27))
        return .init(locations: locations, stations: simulateRetry && simulatedAttempts == 1 ? nil : stations)
    }

    private var bomStatus: String {
        let source = simulateReconnect ? "Sample data" : "Bureau of Meteorology"
        if mode == .paused { return "\(source) · Paused" }
        if networkAvailable == false { return "\(source) · Waiting for network" }
        if liveData.fetching { return "\(source) · Updating" }
        if liveData.hasFailure { return "\(source) · Will retry automatically" }
        if let next = liveData.nextStartupRequest {
            let minutes = max(1, Int(ceil(next.timeIntervalSince(now) / 60)))
            return "\(source) · Next update in \(minutes) min"
        }
        return source
    }
}

private struct TownPicker: View {
    let index: TownIndex
    let selection: String
    let catalogueLoaded: Bool
    let updatesEnabled: Bool
    let finish: (Town?) -> Void
    @State private var query = ""

    private var pickerHint: String {
        if catalogueLoaded { return "Queensland forecast locations · Other states and territories use samples" }
        if updatesEnabled { return "Return to a QLD town to finish loading Queensland locations" }
        return "Start BOM updates in a QLD town to load all Queensland locations"
    }

    var body: some View {
        let matches = index.search(query)
        VStack(alignment: .leading, spacing: 30) {
            Text("Choose a location").font(.title.bold())
            Text(pickerHint).font(.system(size: 28)).foregroundStyle(.secondary)
            TextField("Search by town or state abbreviation", text: $query)
                .autocorrectionDisabled()
            if matches.isEmpty {
                Text("No matching locations").padding(.vertical)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 26) {
                        ForEach(matches) { town in
                            Button { finish(town) } label: {
                                HStack {
                                    Text(town.label)
                                    Spacer()
                                    if selection == town.id { Image(systemName: "checkmark") }
                                }
                            }
                            .accessibilityIdentifier(town.id)
                        }
                    }.padding(32)
                }
            }
        }
        .frame(maxWidth: 970)
        .padding(.top, 30)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.64).ignoresSafeArea())
        .onExitCommand { finish(nil) }
    }
}
