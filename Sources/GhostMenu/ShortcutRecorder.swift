import AppKit
import MenuBarCore
import SwiftUI

/// Shows the shortcut. Click it, then press new keys to change it.
struct ShortcutRecorder: View {
    @Binding var shortcut: Shortcut
    /// The current shortcut has to stop working while listening, or pressing it would open the row.
    var isRecordingChanged: (Bool) -> Void = { _ in }
    /// Why the last keys pressed weren't accepted.
    @Binding var problem: String?
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            if shortcut != .standard, monitor == nil {
                Button { shortcut = .standard; problem = nil } label: {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Use \(Shortcut.standard.label) again")
                .accessibilityLabel("Reset shortcut")
            }
            Button(monitor == nil ? shortcut.label : "Press keys…") { monitor == nil ? start() : stop() }
                .buttonStyle(InfoUpdateButtonStyle(compact: true))
                .fixedSize()
                .accessibilityLabel(monitor == nil ? "Change shortcut, \(shortcut.label)" : "Press the new shortcut")
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func start() {
        problem = nil
        isRecordingChanged(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let new = Shortcut(event)
            if event.keyCode == 53, new.modifiers == 0 { // Escape
                stop()
            } else if !new.isAllowed {
                problem = "Hold ⌃ or ⌘ and at least one more, such as ⌥ or ⇧."
            } else if new.isUsedByMacOS {
                problem = "macOS already uses \(new.label)."
            } else {
                shortcut = new
                problem = nil
                stop()
            }
            return nil
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        isRecordingChanged(false)
    }
}
