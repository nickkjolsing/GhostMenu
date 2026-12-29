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

extension NSScreen {
    /// Stays the same while the display is connected, unlike the screen object itself.
    var displayID: CGDirectDisplayID? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
}

/// Keeps the list of hidden apps current without constantly questioning every app.
/// Each display has its own menu bar with its own room, so each has its own list.
@MainActor
final class MenuBarModel: ObservableObject {
    /// What's hidden on `displayID`.
    @Published private(set) var hidden: [HiddenApp] = []
    @Published private(set) var hasAccess = AXIsProcessTrusted()
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    /// Whether the last look matched what macOS says it is hiding. Right after launch it
    /// often doesn't, and then an empty list only means "don't know yet".
    private(set) var isSettled = false
    /// The display the list is for: the one with the strip, or else the one in use.
    private(set) var displayID: CGDirectDisplayID?
    /// Where the strip is, while it's open.
    var stripDisplay: CGDirectDisplayID? { didSet { followDisplay() } }
    private var looks: [CGDirectDisplayID: Look] = [:]
    private var timer: Timer?
    private var lastVisibility: [CGDirectDisplayID: [Bool]] = [:]
    /// Scans left to spend while the result disagrees with what macOS says it is hiding.
    private var retries = 0
    private var scan: Task<Void, Never>?

    private struct Look {
        var hidden: [HiddenApp] = []
        var isSettled = false
    }

    /// The strip's display, or the one in use when there is no strip or it was unplugged.
    var screen: NSScreen? { NSScreen.screens.first { stripDisplay != nil && $0.displayID == stripDisplay } ?? NSScreen.main }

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
        // The ghost's own window moves to whichever display is in use.
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeScreenNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.followDisplay() }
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
        followDisplay()
        let visibility = Self.visibility(MenuBarScanner.windows())
        if visibility != lastVisibility || AXIsProcessTrusted() != hasAccess {
            retries = 5
            refresh()
        } else if retries > 0, looks.values.contains(where: { !$0.isSettled }) {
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
            guard AXIsProcessTrusted() else {
                self?.looks = [:]
                self?.publish()
                return
            }
            let (extras, windows) = await Task.detached(priority: .userInitiated) {
                (MenuBarScanner.extras(), MenuBarScanner.windows())
            }.value
            guard !Task.isCancelled, let self else { return }
            self.lastVisibility = Self.visibility(windows)
            self.looks = Self.bars().reduce(into: [:]) { looks, bar in
                let visibility = self.lastVisibility[bar.key] ?? []
                // Nothing at all is drawn while the whole menu bar is away, such as in full
                // screen. That says nothing about what the menu bar has room for.
                if !visibility.isEmpty, !visibility.contains(true) {
                    looks[bar.key] = self.looks[bar.key] ?? Look(isSettled: true)
                    return
                }
                let hidden = Self.hiddenApps(in: extras, windows: windows, bar: bar.value)
                looks[bar.key] = Look(hidden: hidden, isSettled: visibility.filter { !$0 }.count == hidden.count)
            }
            self.publish()
        }
    }

    /// Switches to another display's list when that display comes into use.
    private func followDisplay() {
        if screen?.displayID != displayID { publish() }
    }

    private func publish() {
        displayID = screen?.displayID
        let look = displayID.flatMap { looks[$0] } ?? Look()
        isSettled = look.isSettled
        hidden = look.hidden
    }

    private static func bars() -> [CGDirectDisplayID: (frame: CGRect, notch: CGRect?)] {
        NSScreen.screens.reduce(into: [:]) { bars, screen in
            if let id = screen.displayID { bars[id] = menuBar(on: screen) }
        }
    }

    private static func visibility(_ windows: [BarWindow]) -> [CGDirectDisplayID: [Bool]] {
        bars().mapValues { HiddenItems.visibility(windows, barFrame: $0.frame) }
    }

    private static func hiddenApps(in extras: [MenuBarScanner.Extra], windows: [BarWindow],
                                   bar: (frame: CGRect, notch: CGRect?)) -> [HiddenApp] {
        let otherBars = bars().values.map(\.frame).filter { $0 != bar.frame }
        return extras
            .filter { $0.app.processIdentifier != getpid() }
            .filter { HiddenItems.isHidden($0.frame, windows: windows, barFrame: bar.frame,
                                           notch: bar.notch, otherBars: otherBars) }
            .sorted { $0.frame.minX < $1.frame.minX }
            .map { extra in
                HiddenApp(id: "\(extra.app.processIdentifier)-\(extra.index)",
                          name: HiddenItems.name(app: extra.app.localizedName, label: extra.label,
                                                 hasSiblings: extra.hasSiblings),
                          icon: extra.app.icon ?? NSWorkspace.shared.icon(for: .applicationBundle),
                          element: extra.element, pid: extra.app.processIdentifier)
            }
    }

    /// A display's menu bar, in the top-left coordinates that windows use.
    static func menuBar(on screen: NSScreen) -> (frame: CGRect, notch: CGRect?)? {
        guard let primary = NSScreen.screens.first else { return nil }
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
