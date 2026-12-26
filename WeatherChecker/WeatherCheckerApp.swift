import SwiftUI

@main
struct WeatherCheckerApp: App {
    private let sample = try? Sample.load()

    var body: some Scene {
        WindowGroup {
            if let sample {
                Dashboard(sample: sample)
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
    @State private var showingBOM = false
    @State private var updatesEnabled = false
    @State private var fetching = false
    @State private var liveData = CairnsLive.DashboardData()

    private let arguments = ProcessInfo.processInfo.arguments
    private var fast: Bool { arguments.contains("-fast") }
    private var simulation: Simulation {
        if arguments.contains("-offline") { return .offline }
        return arguments.contains("-outage") ? .outage : .standard
    }

    var body: some View {
        let town = sample.index.restore(townID)
        let isCairns = town.id == CairnsSample.town.id
        let live = isCairns && showingBOM
        let activeUpdates = isCairns && updatesEnabled && phase == .active && session.screen != .picker
        let report = live ? liveData.report(at: now)
                          : store.report(for: town, at: now)
        ZStack {
            Landscape().ignoresSafeArea()
            if session.screen == .picker {
                TownPicker(index: sample.index, selection: town.id) { selection in
                    if let selection { townID = selection }
                    session.show(.glance)
                }
            } else {
                WeatherView(report: report, now: now, ambient: session.screen == .ambient,
                            offline: store.offline,
                            bomStatus: live ? bomStatus : nil) {
                    controls(canFetch: isCairns)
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
            fetching = false
            guard activeUpdates else { return }
            while !Task.isCancelled {
                let requested = liveData.begin(at: .now)
                if !requested.isEmpty {
                    fetching = true
                    let result = await CairnsLive.fetch(requested)
                    guard !Task.isCancelled else { return }
                    now = .now
                    liveData.apply(result, requested: requested)
                    fetching = false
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
                    Button(updatesEnabled ? "Pause BOM updates" : "Start BOM updates") {
                        session.interact()
                        showingBOM = true
                        updatesEnabled.toggle()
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

    private var bomStatus: String {
        if !updatesEnabled { return "Bureau of Meteorology · Paused" }
        if fetching { return "Bureau of Meteorology · Updating" }
        if liveData.hasFailure { return "Bureau of Meteorology · Update unavailable" }
        return "Bureau of Meteorology"
    }
}

private struct TownPicker: View {
    let index: TownIndex
    let selection: String
    let finish: (String?) -> Void
    @State private var query = ""

    var body: some View {
        let matches = index.search(query)
        VStack(alignment: .leading, spacing: 30) {
            Text("Choose a location").font(.title.bold())
            Text("Sample locations across Australia").foregroundStyle(.secondary)
            TextField("Search by town or state abbreviation", text: $query)
                .autocorrectionDisabled()
            if matches.isEmpty {
                Text("No matching sample locations").padding(.vertical)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 26) {
                        ForEach(matches) { town in
                            Button { finish(town.id) } label: {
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
