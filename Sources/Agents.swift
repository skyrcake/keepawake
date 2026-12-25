import Foundation
import IOKit.pwr_mgt
import SQLite3

/// Notices when any AI agent works. Each one writes a session log on this Mac while it works,
/// so the date of the last write is enough. The content is never read.
final class Agents {
    struct Source {
        let name: String
        let folder: String
        let endings: [String]
    }

    static let sources = [
        Source(name: "Claude", folder: ".claude/projects", endings: ["jsonl"]),
        Source(name: "Codex", folder: ".codex/sessions", endings: ["jsonl"]),
        Source(name: "Gemini", folder: ".gemini/tmp", endings: ["json", "jsonl"]),
        Source(name: "Antigravity", folder: ".gemini/antigravity-cli/brain", endings: ["json", "jsonl"]),
        Source(name: "Antigravity", folder: ".gemini/antigravity-cli/conversations", endings: ["pb", "db", "db-wal"]),
        Source(name: "Antigravity", folder: ".gemini/antigravity-cli/implicit", endings: ["pb"]),
        Source(name: "Cursor", folder: ".cursor/projects", endings: ["jsonl"]),
        Source(name: "Copilot", folder: ".copilot/session-state", endings: ["jsonl", "json", "yaml"]),
        Source(name: "Goose", folder: ".local/share/goose/sessions", endings: ["jsonl", "db-wal"]),
        Source(name: "Droid", folder: ".factory/sessions", endings: ["jsonl"]),
    ]
    /// OpenCode writes to its database even when idle, so the date comes from its last message.
    static let openCode = ".local/share/opencode/opencode.db"

    static let unknownAgent = "A command"

    static var names: [String] { Set(sources.map(\.name) + ["OpenCode"]).sorted() }

    /// An agent can stay silent during a long command. In 18,936 measured steps, 17 took longer.
    static let quietDelay: TimeInterval = 15 * 60

    let home: URL
    private let queue = DispatchQueue(label: "local.sleepless.agents", qos: .utility)
    private var stream: FSEventStreamRef?
    private var watched: [String] = []
    private var last: [String: Date] = [:]

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    deinit { stopWatching() }

    /// Agents that wrote within the quiet delay, the latest first.
    var active: [Status.Activity] {
        last.map { (name: $0.key, date: $0.value) }
            .filter { -$0.date.timeIntervalSinceNow < Self.quietDelay }
            .sorted { $0.date > $1.date }
    }

    /// Name of the agent at work, or nil. An agent missing from the list counts when it runs
    /// under `caffeinate`, the macOS command that says "stay awake while this runs".
    var working: String? {
        active.first?.name ?? (Self.caffeinated ? Self.unknownAgent : nil)
    }

    /// Watches the folders, then checks every file once. Call it regularly: macOS does not
    /// report writes to a file that an agent keeps open, and new folders can appear.
    func refresh() {
        let folders = Self.sources.map { path($0.folder) }.filter { FileManager.default.fileExists(atPath: $0) }
        if folders != watched { watch(folders) }
        queue.async { [weak self] in
            guard let self else { return }
            let found = self.newest()
            DispatchQueue.main.async { found.forEach(self.note) }
        }
    }

    private func note(_ name: String, _ date: Date) {
        if date > last[name] ?? .distantPast { last[name] = date }
    }

    /// The real path, as macOS reports it in folder events.
    private func path(_ folder: String) -> String {
        let path = home.appendingPathComponent(folder).path
        guard let real = realpath(path, nil) else { return path }
        defer { free(real) }
        return String(cString: real)
    }

    private func newest() -> [String: Date] {
        var best: [String: Date] = [:]
        best["OpenCode"] = openCodeDate()
        for source in Self.sources {
            guard let files = FileManager.default.enumerator(
                at: URL(fileURLWithPath: path(source.folder)), includingPropertiesForKeys: [.contentModificationDateKey]
            ) else { continue }
            for case let file as URL in files where source.endings.contains(file.pathExtension) {
                let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                if let date, date > best[source.name] ?? .distantPast { best[source.name] = date }
            }
        }
        return best
    }

    private func openCodeDate() -> Date? {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(path(Self.openCode), &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        // The table was called "message" in earlier versions.
        for table in ["session_message", "message"] {
            var query: OpaquePointer?
            defer { sqlite3_finalize(query) }
            guard sqlite3_prepare_v2(db, "select max(time_updated) from \(table)", -1, &query, nil) == SQLITE_OK,
                  sqlite3_step(query) == SQLITE_ROW else { continue }
            return Date(timeIntervalSince1970: Double(sqlite3_column_int64(query, 0)) / 1000)
        }
        return nil
    }

    static var caffeinated: Bool {
        var result: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&result) == kIOReturnSuccess,
              let processes = result?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return false }
        let types = [kIOPMAssertionTypePreventUserIdleSystemSleep, kIOPMAssertionTypePreventSystemSleep]
        return processes.values.joined().contains {
            $0["Process Name"] as? String == "caffeinate" && types.contains($0["AssertType"] as? String ?? "")
        }
    }

    // MARK: Folder events

    /// Reports a new write within a second, so closing the lid right after a request works.
    private func watch(_ folders: [String]) {
        stopWatching()
        watched = folders
        guard !folders.isEmpty else { return }
        var context = FSEventStreamContext()
        context.info = Unmanaged.passUnretained(self).toOpaque()
        let flags = kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes
        stream = FSEventStreamCreate(nil, { _, info, _, paths, _, _ in
            guard let info else { return }
            let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            Unmanaged<Agents>.fromOpaque(info).takeUnretainedValue().changed(paths)
        }, &context, folders as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1,
            FSEventStreamCreateFlags(flags))
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    private func stopWatching() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    private func changed(_ paths: [String]) {
        for file in paths {
            let source = Self.sources.first {
                file.hasPrefix(path($0.folder) + "/") && $0.endings.contains((file as NSString).pathExtension)
            }
            guard let source,
                  let date = try? FileManager.default.attributesOfItem(atPath: file)[.modificationDate] as? Date
            else { continue }
            note(source.name, date)
        }
    }
}
