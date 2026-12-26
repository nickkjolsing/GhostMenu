import AppKit
import ApplicationServices
import MenuBarCore
import ServiceManagement

/// Accessibility elements are immutable references that are safe to use from any thread.
struct HiddenApp: Identifiable, @unchecked Sendable {
    var id: String
    var name: String
    var icon: NSImage
    var element: AXUIElement
    var pid: pid_t
}

/// Keeps the list of hidden apps current without constantly questioning every app.
@MainActor
final class MenuBarModel: ObservableObject {
    @Published private(set) var hidden: [HiddenApp] = []
    @Published private(set) var hasAccess = AXIsProcessTrusted()
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    /// Whether the last look matched what macOS says it is hiding. Right after launch it
    /// often doesn't, and then an empty list only means "don't know yet".
    private(set) var isSettled = false
    private var timer: Timer?
    private var lastVisibility: [Bool] = []
    /// Scans left to spend while the result disagrees with what macOS says it is hiding.
    private var retries = 0
    private var scan: Task<Void, Never>?

    func start() {
        // The default for every request, so an app that hangs can't hold things up for long.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification, NSWorkspace.didWakeNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkSoon() }
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkSoon() }
        }
        // Reading window positions is cheap; apps are only asked when something appears or disappears.
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        retries = 5
        refresh()
    }

    private func checkSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.check() }
    }

    /// Looks for changes now instead of at the next regular check.
    func check() {
        let visibility = Self.visibility(MenuBarScanner.windows())
        if visibility != lastVisibility || AXIsProcessTrusted() != hasAccess {
            retries = 5
            refresh()
        } else if retries > 0, visibility.filter({ !$0 }).count != hidden.count {
            // Items were still moving during the last scan, so some didn't match up.
            retries -= 1
            refresh()
        }
    }

    /// Asks every app for its menu bar items off the main thread; a busy app can be slow to answer.
    func refresh() {
        hasAccess = AXIsProcessTrusted()
        scan?.cancel()
        scan = Task { [weak self] in
            guard AXIsProcessTrusted(), let bar = Self.menuBar() else {
                self?.hidden = []
                return
            }
            let (extras, windows) = await Task.detached(priority: .userInitiated) {
                (MenuBarScanner.extras(), MenuBarScanner.windows())
            }.value
            guard !Task.isCancelled, let self else { return }
            self.lastVisibility = Self.visibility(windows)
            let hidden = Self.hiddenApps(in: extras, windows: windows, bar: bar)
            self.isSettled = self.lastVisibility.filter { !$0 }.count == hidden.count
            self.hidden = hidden
        }
    }

    private static func visibility(_ windows: [BarWindow]) -> [Bool] {
        menuBar().map { HiddenItems.visibility(windows, barFrame: $0.frame) } ?? []
    }

    private static func hiddenApps(in extras: [MenuBarScanner.Extra], windows: [BarWindow],
                                   bar: (frame: CGRect, notch: CGRect?)) -> [HiddenApp] {
        extras
            .filter { $0.app.processIdentifier != getpid() }
            .filter { HiddenItems.isHidden($0.frame, windows: windows, barFrame: bar.frame, notch: bar.notch) }
            .sorted { $0.frame.minX < $1.frame.minX }
            .map { extra in
                HiddenApp(id: "\(extra.app.processIdentifier)-\(extra.index)",
                          name: HiddenItems.name(app: extra.app.localizedName, label: extra.label,
                                                 hasSiblings: extra.hasSiblings),
                          icon: extra.app.icon ?? NSWorkspace.shared.icon(for: .applicationBundle),
                          element: extra.element, pid: extra.app.processIdentifier)
            }
    }

    /// The menu bar with a notch, or the main one, in the top-left coordinates that windows use.
    static func menuBar() -> (frame: CGRect, notch: CGRect?)? {
        guard let primary = NSScreen.screens.first,
              let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return nil }
        let height = max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY, 24)
        let top = primary.frame.maxY - screen.frame.maxY
        let frame = CGRect(x: screen.frame.minX, y: top, width: screen.frame.width, height: height)
        guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { return (frame, nil) }
        return (frame, CGRect(x: left.maxX, y: top, width: right.minX - left.maxX, height: height))
    }

    // MARK: - Permissions and login

    func requestAccess() {
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(prompt)
    }

    func openAccessibilitySettings() {
        requestAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        try? enabled ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
