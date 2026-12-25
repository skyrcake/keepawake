import Foundation

struct Conditions {
    var percent: Int?
    var onAC = true
    var tempC: Int?
    var thermalPressure = false
    /// Lid closed with no external display: the Mac may be in a bag.
    var closed = false
    /// An AI agent is at work.
    var working = false
}

enum Mode: String { case agents, always, never }
enum Hold { case quiet, battery, heat }

/// Decides when the Mac stays awake. No system calls, so tests cover every rule.
struct Vigil {
    static let batteryFloor = 10
    static let batteryResume = 14
    static let maxTempC = 40
    static let heatDelay: TimeInterval = 30

    private(set) var mode: Mode
    private(set) var hold: Hold?
    private var hotSince: TimeInterval?

    init(_ mode: Mode) { self.mode = mode }

    var awake: Bool { mode != .never && hold == nil }

    mutating func set(_ mode: Mode) {
        self.mode = mode
        release()
    }

    private mutating func release() {
        hold = nil
        hotSince = nil
    }

    /// A hold ends only once the Mac is open again. A Mac that cools down in a bag stays asleep.
    mutating func update(_ c: Conditions, now: TimeInterval) {
        guard mode != .never else { return release() }
        switch hold {
        case nil:
            if mode == .agents, !c.working {
                hold = .quiet
            } else if isLow(c, Self.batteryFloor) {
                hold = .battery
            } else if c.closed, c.thermalPressure || (c.tempC ?? 0) >= Self.maxTempC {
                let since = hotSince ?? now
                hotSince = since
                if now - since >= Self.heatDelay { hold = .heat }
            } else {
                hotSince = nil
            }
        case .quiet: resume(if: c.working, c, now)
        case .battery: resume(if: !isLow(c, Self.batteryResume - 1), c, now)
        case .heat: resume(if: true, c, now)
        }
    }

    private mutating func resume(if ready: Bool, _ c: Conditions, _ now: TimeInterval) {
        guard ready, !c.closed else { return }
        release()
        update(c, now: now)
    }

    private func isLow(_ c: Conditions, _ floor: Int) -> Bool {
        guard !c.onAC, let percent = c.percent else { return false }
        return percent <= floor
    }
}
