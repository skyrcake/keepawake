import AppKit
import IOKit.pwr_mgt
import os
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let log = Logger(subsystem: "local.sleepless", category: "sleep")
    private let defaults = UserDefaults.standard
    private let watchdog = Watchdog()
    private let agents = Agents()
    private let idleSleep = Assertion(kIOPMAssertionTypePreventUserIdleSystemSleep)
    private let displaySleep = Assertion(kIOPMAssertionTypePreventUserIdleDisplaySleep)
    private var item: NSStatusItem?
    private var timer: Timer?
    private var guide: NSWindow?

    var vigil = Vigil(.never)
    private var conditions = Conditions()
    private var blocking = false
    private var failed = false
    private var wasClosed = false
    private var nextPowerCheck: TimeInterval = 0
    private var nextAgentCheck: TimeInterval = 0
    private var nextAttempt: TimeInterval = 0

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_ note: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.item = item

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil
        )
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        let saved = defaults.string(forKey: "mode").flatMap(Mode.init)
        if Permission.installed {
            if defaults.string(forKey: "loginPath") != Bundle.main.bundlePath { openAtLogin() }
            change(to: saved ?? .agents)
        } else {
            tick()
            if saved == nil { DispatchQueue.main.async { self.choose(.agents) } }
        }
    }

    func applicationWillTerminate(_ note: Notification) {
        vigil.set(.never)
        nextAttempt = 0
        apply()
        updateBrightness()
    }

    // MARK: State

    private func tick() {
        let closed = System.lidClosed && !System.hasExternalDisplay
        if now >= nextPowerCheck || closed != wasClosed {
            conditions = System.conditions(closed: closed)
            nextPowerCheck = now + 30
            if vigil.awake, blocking, !System.sleepDisabled { blocking = false }
        }
        if vigil.mode == .agents, now >= nextAgentCheck {
            agents.refresh()
            nextAgentCheck = now + 60
        }
        let agent = vigil.mode == .agents ? agents.working : nil
        conditions.working = agent != nil

        let hold = vigil.hold, wasBlocking = blocking
        vigil.update(conditions, now: now)
        apply()
        updateBrightness()

        if closed != wasClosed {
            log.notice("lid closed: \(closed), sleep blocked: \(self.blocking)")
            if closed, blocking { System.lockScreen() }
        }
        wasClosed = closed

        if vigil.hold != hold {
            let reason = vigil.hold.map { "\($0)" } ?? "none"
            log.notice("hold: \(reason, privacy: .public), AI: \(agent ?? "none", privacy: .public)")
        }
        // macOS does not notice by itself that a Mac closed earlier may sleep now.
        if wasBlocking, !blocking, closed { System.sleep() }
        updateIcon()
    }

    /// Brings macOS in line with the decision. A failed attempt waits 30 seconds.
    private func apply() {
        let wanted = vigil.awake
        if wanted == blocking {
            failed = false
        } else if now >= nextAttempt {
            if wanted { watchdog.arm(Permission.restoreCommand) }
            failed = !Permission.setSleepDisabled(wanted)
            if failed {
                log.error("change refused, sleep to block: \(wanted)")
                nextAttempt = now + 30
            } else {
                blocking = wanted
            }
            if !blocking { watchdog.disarm() }
        }
        idleSleep.set(blocking)
        displaySleep.set(blocking && conditions.closed)
    }

    /// The saved level survives a crash. A failed restore is tried again at the next tick.
    private func updateBrightness() {
        let saved = defaults.object(forKey: "brightness") as? Float
        if blocking, conditions.closed {
            guard let current = System.brightness, current > 0 else { return }
            if saved == nil { defaults.set(current, forKey: "brightness") }
            log.notice("display dark: \(System.setBrightness(0))")
        } else if let saved, System.setBrightness(saved) {
            defaults.removeObject(forKey: "brightness")
            log.notice("brightness restored: \(saved)")
        }
    }

    @objc private func didWake() {
        nextPowerCheck = 0
        tick()
    }

    // MARK: Menu

    private var status: String {
        if failed { return "Couldn’t change the sleep setting" }
        return Status.text(mode: vigil.mode, hold: vigil.hold, active: agents.active)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: status, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Keep My Mac Awake"))
        for (title, mode) in [("Until All AI Sessions Are Done", Mode.agents), ("Always", .always), ("Never", .never)] {
            let item = add(title, #selector(pick(_:)), to: menu)
            item.representedObject = mode
            item.state = vigil.mode == mode ? .on : .off
        }
        menu.addItem(.separator())
        add("How It Works", #selector(showGuide), to: menu)
        add("Quit", #selector(quit), to: menu)
        let uninstall = add("Uninstall…", #selector(uninstall), to: menu)
        uninstall.keyEquivalentModifierMask = .option
        uninstall.isAlternate = true
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        item.keyEquivalentModifierMask = []
        return item
    }

    private func updateIcon() {
        let paused = failed || vigil.hold == .battery || vigil.hold == .heat
        let icon: CanIcon = blocking ? .awake : (paused ? .problem : .asleep)
        let state = status
        guard item?.button?.toolTip != state else { return }
        item?.button?.image = icon.image(description: "KeepAwake: \(state)")
        item?.button?.toolTip = state
    }

    @objc private func pick(_ item: NSMenuItem) {
        if let mode = item.representedObject as? Mode { choose(mode) }
    }

    private func choose(_ mode: Mode) {
        guard mode != .never, !Permission.installed else { return change(to: mode) }
        guard Permission.install() else { return change(to: .never) }
        openAtLogin()
        change(to: mode)
    }

    /// macOS remembers where the app was. An app that moved has to register again.
    private func openAtLogin() {
        try? SMAppService.mainApp.unregister()
        do {
            try SMAppService.mainApp.register()
            defaults.set(Bundle.main.bundlePath, forKey: "loginPath")
        } catch {
            log.error("login item refused: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func change(to mode: Mode) {
        defaults.set(mode.rawValue, forKey: "mode")
        vigil.set(mode)
        nextAttempt = 0
        nextPowerCheck = 0
        nextAgentCheck = 0
        tick()
    }

    @objc private func showGuide() {
        let guide = guide ?? Guide.window()
        self.guide = guide
        NSApp.activate()
        guide.makeKeyAndOrderFront(nil)
    }

    @objc private func quit() { NSApp.terminate(nil) }

    /// Leaves nothing behind: permission, login item, settings and the app itself.
    @objc private func uninstall() {
        guard !Permission.installed || Permission.remove() else { return }
        blocking = false
        vigil.set(.never)
        updateBrightness()
        try? SMAppService.mainApp.unregister()
        if let id = Bundle.main.bundleIdentifier { defaults.removePersistentDomain(forName: id) }
        NSWorkspace.shared.recycle([Bundle.main.bundleURL]) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
