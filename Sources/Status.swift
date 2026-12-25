import Foundation

/// The sentence at the top of the menu. It says why the Mac stays awake, or why it may sleep.
enum Status {
    typealias Activity = (name: String, date: Date)

    /// An AI that wrote this recently is at work. Later, the menu shows how long is left.
    static let workingDelay: TimeInterval = 2 * 60

    static func text(mode: Mode, hold: Hold?, active: [Activity], now: Date = Date()) -> String {
        switch (mode, hold) {
        case (.never, _): return "Off: your Mac sleeps as usual"
        case (_, .battery): return "Paused: low battery"
        case (_, .heat): return "Paused: your Mac is hot"
        case (_, .quiet): return "Your Mac can sleep: all AI sessions are done"
        case (.always, nil): return "Awake until you choose another option"
        case (.agents, nil): break
        }
        let working = active.filter { now.timeIntervalSince($0.date) < workingDelay }.map(\.name).sorted()
        if !working.isEmpty {
            let names = working.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
            return "Awake: \(names) \(working.count == 1 ? "is" : "are") working"
        }
        guard let latest = active.max(by: { $0.date < $1.date }) else {
            return "Awake: a command runs under caffeinate"
        }
        let quiet = now.timeIntervalSince(latest.date)
        let left = max(1, Int(((Agents.quietDelay - quiet) / 60).rounded(.up)))
        return "Awake for \(left) more min: \(latest.name) was active \(Int(quiet / 60)) min ago"
    }
}
