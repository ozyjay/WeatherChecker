import Foundation

struct DisplaySession {
    enum Screen { case glance, picker, ambient }
    enum Control: Hashable { case location, ambient, live, resume }

    private(set) var screen = Screen.glance
    private(set) var focus = Control.location
    private(set) var lastInput = Date.now

    mutating func interact(at now: Date = .now) {
        lastInput = now
        if screen == .ambient {
            screen = .glance
            focus = .location
        }
    }

    mutating func show(_ next: Screen, at now: Date = .now) {
        lastInput = now
        screen = next
        focus = next == .ambient ? .resume : .location
    }

    mutating func tick(at now: Date, idleSeconds: TimeInterval) {
        if screen == .glance && now.timeIntervalSince(lastInput) >= idleSeconds {
            show(.ambient, at: now)
        }
    }
}

enum Simulation {
    case standard, offline, outage

    func refresh(_ store: inout WeatherStore, sample: Sample, cycle: Int, now: Date) {
        if self == .offline || (self == .outage && cycle == 1) {
            store.failRefresh()
        } else {
            store.refresh(from: sample, at: now)
        }
    }
}
