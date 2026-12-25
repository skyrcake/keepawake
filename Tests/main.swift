import AppKit

var failures = 0
func check(_ name: String, _ ok: Bool) {
    print(ok ? "ok      \(name)" : "FAIL    \(name)")
    if !ok { failures += 1 }
}

func battery(_ percent: Int, ac: Bool = false, closed: Bool = false) -> Conditions {
    Conditions(percent: percent, onAC: ac, tempC: 30, closed: closed)
}
func heat(_ temp: Int, pressure: Bool = false, closed: Bool = true) -> Conditions {
    Conditions(percent: 80, onAC: false, tempC: temp, thermalPressure: pressure, closed: closed)
}

func agents(_ working: Bool, closed: Bool = false, percent: Int = 80) -> Conditions {
    Conditions(percent: percent, onAC: false, tempC: 30, closed: closed, working: working)
}

/// The part of the canvas an icon covers, and its pixels, at Retina size.
func rendered(_ icon: CanIcon) -> (box: NSRect, pixels: [Bool]) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 44, pixelsHigh: 36, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    icon.image(description: "").draw(in: NSRect(x: 0, y: 0, width: 44, height: 36))
    NSGraphicsContext.restoreGraphicsState()
    var box = NSRect.null, pixels: [Bool] = []
    for y in 0..<36 {
        for x in 0..<44 {
            let inked = (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5
            pixels.append(inked)
            if inked { box = box.union(NSRect(x: x, y: y, width: 1, height: 1)) }
        }
    }
    return (box, pixels)
}

func testIcons() {
    let icons = CanIcon.allCases.map(rendered)
    check("icons: same size in every state", icons.allSatisfy { !$0.box.isNull && $0.box == icons[0].box })
    check("icons: every state looks different", Set(icons.map(\.pixels)).count == icons.count)
}

func testRules() {
    var v = Vigil(.never)
    v.update(battery(80), now: 0)
    check("off: normal sleep", !v.awake)

    v = Vigil(.always)
    v.update(battery(11), now: 0)
    check("11%: stays awake", v.awake)
    v.update(battery(10, ac: true), now: 0)
    check("10% on AC: stays awake", v.awake)
    v.update(battery(10), now: 0)
    check("10% on battery: pauses", v.hold == .battery)
    v.update(battery(13), now: 0)
    check("13%: still paused", v.hold == .battery)
    v.update(battery(50, ac: true, closed: true), now: 0)
    check("on AC but lid closed: still paused", v.hold == .battery)
    v.update(battery(14), now: 0)
    check("14%, lid open: resumes", v.awake)

    v = Vigil(.always)
    v.update(heat(45, pressure: true, closed: false), now: 0)
    v.update(heat(45, pressure: true, closed: false), now: 60)
    check("hot but lid open: stays awake", v.awake)
    v.update(heat(40), now: 100)
    check("40°C, lid closed: waits 30 s", v.awake)
    v.update(heat(39), now: 120)
    v.update(heat(40), now: 140)
    check("a single peak does not pause", v.awake)
    v.update(heat(40), now: 170)
    check("40°C for 30 s: pauses", v.hold == .heat)
    v.update(heat(25), now: 400)
    check("cooler but still closed: still paused", v.hold == .heat)
    v.update(heat(25, closed: false), now: 401)
    check("lid opened: resumes", v.awake)

    v = Vigil(.always)
    v.update(battery(9), now: 0)
    v.set(.always)
    check("picking a mode ends a pause", v.awake)

    v = Vigil(.agents)
    v.update(agents(true), now: 0)
    check("an AI works: stays awake", v.awake)
    v.update(agents(true, closed: true), now: 1)
    check("an AI works, lid closed: stays awake", v.awake)
    v.update(agents(false, closed: true), now: 2)
    check("the AI is done: sleep is allowed", v.hold == .quiet)
    v.update(agents(true, closed: true), now: 3)
    check("an AI starts, lid closed: stays asleep", v.hold == .quiet)
    v.update(agents(true), now: 4)
    check("an AI works, lid opened: resumes", v.awake)
    v.update(agents(false), now: 5)
    v.update(agents(true, percent: 9), now: 6)
    check("an AI starts at 9% battery: pauses at once", v.hold == .battery)
    v = Vigil(.always)
    v.update(agents(false, closed: true), now: 0)
    check("Always, no AI: stays awake", v.awake)
}

func testStatus() {
    let now = Date()
    func ago(_ name: String, _ minutes: Double) -> Status.Activity { (name, now.addingTimeInterval(-minutes * 60)) }
    func text(_ mode: Mode, _ hold: Hold? = nil, _ active: [Status.Activity] = []) -> String {
        Status.text(mode: mode, hold: hold, active: active, now: now)
    }
    check("status: one AI works", text(.agents, nil, [ago("Claude", 0)]) == "Awake: Claude is working")
    check("status: two AIs work", text(.agents, nil, [ago("Codex", 1), ago("Claude", 0), ago("Goose", 9)])
        == "Awake: Claude and Codex are working")
    check("status: time left", text(.agents, nil, [ago("Claude", 6), ago("Codex", 11)])
        == "Awake for 9 more min: Claude was active 6 min ago")
    check("status: last minute", text(.agents, nil, [ago("Claude", 14.9)])
        == "Awake for 1 more min: Claude was active 14 min ago")
    check("status: unknown AI", text(.agents) == "Awake: a command runs under caffeinate")
    check("status: all done", text(.agents, .quiet) == "Your Mac can sleep: all AI sessions are done")
    check("status: pauses", text(.always, .battery) == "Paused: low battery" && text(.agents, .heat).contains("hot"))
    check("status: always and never", text(.always).hasPrefix("Awake") && text(.never).hasPrefix("Off"))
}

func testSystem() {
    let c = System.conditions(closed: false)
    check("battery: \(c.percent ?? -1)%", (0...100).contains(c.percent ?? -1))
    check("temperature: \(c.tempC ?? -1)°C", (1...80).contains(c.tempC ?? -1))
    check("brightness", System.brightness != nil)
    check("screen lock available", System.canLock)
    for (name, script) in [("install", Permission.installScript), ("remove", Permission.removeScript)] {
        var error: NSDictionary?
        let source = NSAppleScript(source: Permission.adminSource(script, prompt: "it's a \"quoted\" test"))
        check("administrator request \"\(name)\" is valid", source?.compileAndReturnError(&error) == true)
    }
}

/// Opens the real menu, saves a picture of it, then closes it.
func captureMenu(_ path: String, paused: Bool) {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let delegate = AppDelegate()
    delegate.vigil.set(.agents)
    if paused { delegate.vigil.update(agents(true, percent: 9), now: 0) }
    let menu = NSMenu()
    delegate.menuNeedsUpdate(menu)
    let timer = Timer(timeInterval: 0.6, repeats: false) { _ in
        let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        let mine = list.filter { $0[kCGWindowOwnerPID as String] as? pid_t == getpid() }
        for window in mine {
            guard let id = window[kCGWindowNumber as String] as? Int else { continue }
            print("window \(id):", run("/usr/sbin/screencapture", ["-x", "-o", "-l\(id)", path]))
        }
        print(menu.items.map { $0.isSeparatorItem ? "---" : "\($0.state == .on ? "✓ " : "")\($0.title)\($0.isEnabled ? "" : " (disabled)")" })
        menu.cancelTracking()
    }
    RunLoop.main.add(timer, forMode: .common)
    let screen = NSScreen.main!.visibleFrame
    menu.popUp(positioning: nil, at: NSPoint(x: screen.midX, y: screen.midY), in: nil)
}

switch CommandLine.arguments.dropFirst().first {
case "rule":
    print(Permission.rule)
case "script":
    print(Permission.installScript)
case "watchdog", "disarm":
    // Arms the watchdog, then waits to be killed (watchdog) or disarms it (disarm).
    let dog = Watchdog()
    dog.arm("/usr/bin/touch '\(CommandLine.arguments[2])'")
    if CommandLine.arguments[1] == "disarm" { dog.disarm(); exit(0) }
    sleep(30)
case "menu":
    captureMenu(CommandLine.arguments[2], paused: CommandLine.arguments.contains("paused"))
default:
    testRules()
    testIcons()
    testStatus()
    testSystem()
    AgentTests().run()
    print(failures == 0 ? "All tests pass." : "\(failures) failed.")
    exit(failures == 0 ? 0 : 1)
}
