import Foundation
import SQLite3

/// Uses fake sessions in a temporary home folder.
struct AgentTests {
    var home = FileManager.default.temporaryDirectory.appendingPathComponent("sleepless-\(UUID().uuidString)")
    /// Another program may already run under caffeinate on this Mac.
    let nobody = Agents.caffeinated ? Agents.unknownAgent : nil

    func write(_ path: String, minutesAgo: Double = 0) {
        let file = home.appendingPathComponent(path)
        try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! Data("{}\n".utf8).write(to: file)
        let date = Date(timeIntervalSinceNow: -minutesAgo * 60)
        try! FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
    }

    func openCode(minutesAgo: Double) {
        let file = home.appendingPathComponent(Agents.openCode)
        try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        var db: OpaquePointer?
        sqlite3_open(file.path, &db)
        let time = Int((Date().timeIntervalSince1970 - minutesAgo * 60) * 1000)
        sqlite3_exec(db, "create table if not exists session_message(time_updated int); insert into session_message values(\(time))", nil, nil, nil)
        sqlite3_close(db)
    }

    /// Lets events arrive until the answer is the expected one, for 4 seconds at most.
    func wait(_ agents: Agents, for name: String?) -> Bool {
        let end = Date(timeIntervalSinceNow: 4)
        while agents.working != name, Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
        return agents.working == name
    }

    func settle() { RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.5)) }

    func run() {
        defer { try? FileManager.default.removeItem(at: home) }
        write(".codex/sessions/2026/12/25/old.jsonl", minutesAgo: 16)
        write(".codex/sessions/2026/12/25/note.txt")
        openCode(minutesAgo: 600)
        let agents = Agents(home: home)
        agents.refresh()
        settle()
        check("old sessions, OpenCode database touched: nobody works", agents.working == nobody)

        write(".codex/sessions/2026/12/25/new.jsonl")
        check("Codex writes: noticed before the next check", wait(agents, for: "Codex"))

        openCode(minutesAgo: -1)
        agents.refresh()
        check("new OpenCode message: noticed", wait(agents, for: "OpenCode"))

        check("both sessions are followed", Set(agents.active.map(\.name)) == ["Codex", "OpenCode"])

        for source in Agents.sources {
            let other = Agents(home: home.appendingPathComponent(UUID().uuidString))
            let test = AgentTests(home: other.home)
            test.write("\(source.folder)/a/b.\(source.endings[0])")
            other.refresh()
            check("\(source.name) (\(source.folder)): noticed", test.wait(other, for: source.name))
        }

        let empty = Agents(home: home.appendingPathComponent("empty"))
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        process.arguments = ["-i", "/bin/sleep", "10"]
        try! process.run()
        check("unknown AI under caffeinate: noticed", wait(empty, for: Agents.unknownAgent))
        process.terminate()
        process.waitUntilExit()
        if nobody == nil { check("caffeinate done: nobody works", wait(empty, for: nil)) }

        let real = Agents()
        real.refresh()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.5))
        print("info    at work on this Mac now: \(real.working ?? "nobody")")
    }
}
