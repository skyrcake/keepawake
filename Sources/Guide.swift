import AppKit
import SwiftUI

/// The "How It Works" window: what each can means, and which AIs are known.
struct Guide: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Until All AI Sessions Are Done").font(.title2.bold())
            Text("While an AI works, it saves its session on your Mac. KeepAwake looks at the time of the last save. It never reads the session.")
            row(.awake, "An AI saved something in the last 15 minutes",
                "Your Mac stays awake, even with the lid closed.")
            row(.asleep, "No AI saved anything for 15 minutes",
                "All sessions count as done, even one that waits for your answer. Your Mac can sleep.")
            row(.problem, "The battery is at 10%, or the closed Mac is hot",
                "Your Mac can sleep, even if an AI is working.")
            Divider()
            Text("\(Agents.names.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))) work without any setup. Start any other AI in Terminal like this:")
            Text("caffeinate -i your-command").font(.body.monospaced()).textSelection(.enabled)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 440)
    }

    private func row(_ icon: CanIcon, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(nsImage: icon.image(description: "")).resizable().frame(width: 44, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).bold()
                Text(detail).foregroundStyle(.secondary)
            }
        }
    }

    static func window() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: Guide()))
        window.title = "How KeepAwake Works"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
