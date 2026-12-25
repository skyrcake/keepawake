import AppKit

/// A sudo rule lets this account run exactly two commands without a password:
/// block sleep and allow it again. Based on Agent No Sleep (see NOTICES).
enum Permission {
    static let path = "/private/etc/sudoers.d/sleepless-\(getuid())"
    static let rule = "#\(getuid()) ALL=(root) NOPASSWD: "
        + "/usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0"
    static let restoreCommand = "/usr/bin/sudo -n /usr/bin/pmset -a disablesleep 0"

    static let installScript = """
    set -eu
    tmp=$(/usr/bin/mktemp /private/etc/sudoers.d/.sleepless.XXXXXXXX)
    trap '/bin/rm -f "$tmp"' EXIT
    /usr/bin/printf '%s\\n' '\(rule)' > "$tmp"
    /usr/sbin/chown root:wheel "$tmp"
    /bin/chmod 0440 "$tmp"
    /usr/sbin/visudo -cf "$tmp" >/dev/null
    /bin/mv -f "$tmp" \(path)
    """
    static let removeScript = "/usr/bin/pmset -a disablesleep 0; /bin/rm -f \(path)"

    static var installed: Bool { FileManager.default.fileExists(atPath: path) }

    static func install() -> Bool {
        runAsAdmin(installScript, prompt: "KeepAwake wants to keep your Mac awake, even with the lid closed.") && installed
    }

    static func remove() -> Bool {
        runAsAdmin(removeScript, prompt: "KeepAwake wants to restore normal sleep and remove its permission.")
            && !installed
    }

    static func setSleepDisabled(_ on: Bool) -> Bool {
        run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", on ? "1" : "0"])
            && System.sleepDisabled == on
    }

    static func adminSource(_ script: String, prompt: String) -> String {
        "do shell script \(quoted(script)) with prompt \(quoted(prompt)) with administrator privileges"
    }

    private static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private static func runAsAdmin(_ script: String, prompt: String) -> Bool {
        NSApp.activate()
        var error: NSDictionary?
        NSAppleScript(source: adminSource(script, prompt: prompt))?.executeAndReturnError(&error)
        return error == nil
    }
}

/// Runs a command if the app dies without disarming it, for example after a crash.
/// The child waits on a pipe that macOS closes when the app disappears.
final class Watchdog {
    private var process: Process?
    private var pipe: Pipe?

    func arm(_ command: String) {
        guard process == nil else { return }
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "read -r _; \(command)"]
        process.standardInput = pipe
        guard (try? process.run()) != nil else { return }
        self.process = process
        self.pipe = pipe
    }

    func disarm() {
        process?.terminate()
        process?.waitUntilExit()
        process = nil
        pipe = nil
    }
}
