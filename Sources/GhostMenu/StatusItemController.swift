import AppKit
import Combine
import MenuBarCore
import SwiftUI

/// Owns the count in the menu bar and the strip beneath it.
@MainActor
final class StatusItemController: NSObject, NSApplicationDelegate {
    private static let welcomedKey = "Welcomed"
    private static let itemName = "GhostMenu"

    private let model = MenuBarModel()
    private let updater = AppUpdater()
    private let hotKey = HotKey()
    private var statusItem: NSStatusItem!
    private var panel: StripPanel?
    private var clickMonitor: Any?
    private var selection: String?
    /// The app whose window is showing beneath the strip.
    private var opened: (id: String, window: AppOpener.Opened?)?
    /// What was open when the mouse went down. The click itself may close it before the
    /// button acts, and then the button must not open it again.
    private var openAtMouseDown: String?
    private var lastClosed: (id: String, at: Date)?
    private var openedTimer: Timer?
    /// Kept for each display, so moving between them isn't news.
    private var news: [CGDirectDisplayID: HiddenNews] = [:]
    private var hopTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        ProcessInfo.processInfo.disableAutomaticTermination("Menu bar app stays running")
        let defaults = UserDefaults.standard
        // Start near the clock: items furthest left are the first to disappear, and this
        // one must not. Command-dragging it elsewhere is remembered as usual.
        let positionKey = "NSStatusItem Preferred Position \(Self.itemName)"
        if defaults.object(forKey: positionKey) == nil { defaults.set(0, forKey: positionKey) }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = Self.itemName
        if let button = statusItem.button {
            button.image = Artwork.statusIcon()
            button.imagePosition = .imageLeading
            button.imageScaling = .scaleNone
            button.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
        model.$hidden.combineLatest(model.$hasAccess)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)

        hotKey.action = { [weak self] in self?.toggleStrip(selectFirst: true) }
        hotKey.shortcut = ShortcutSetting.current
        updater.willCheckForUpdates = { [weak self] in self?.closeStrip() }
        updater.start()
        model.start()
        if !defaults.bool(forKey: Self.welcomedKey) {
            showWelcome()
        } else if !model.hasAccess {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.showStrip() }
        }
    }

    /// Opening the app again is a way in even when its own icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showStrip()
        return false
    }

    private func update() {
        let hidden = model.hidden.map(\.id), hasAccess = model.hasAccess
        let count = hidden.count
        let isAsleep = count == 0 && hasAccess && model.isSettled
        if isAsleep {
            hopTimer?.invalidate()
            hopTimer = nil
        }
        if hopTimer == nil { statusItem.button?.image = isAsleep ? Artwork.sleepingIcon(height: 18) : Artwork.statusIcon() }
        if let display = model.displayID, news[display, default: HiddenNews(start: Date())].isNews(hidden, at: Date()) { hop() }
        statusItem.button?.title = count > 0 ? " \(count)" : ""
        let summary = !hasAccess ? "Needs Accessibility access"
            : count == 0 ? "Nothing is hidden" : "\(count) hidden \(count == 1 ? "app" : "apps")"
        statusItem.button?.toolTip = summary
        statusItem.button?.setAccessibilityLabel("GhostMenu, \(summary)")
        // Keep the strip still while something is attached to it.
        if panel != nil, opened == nil { render() }
    }

    private func hop() {
        guard hopTimer == nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let start = Date()
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, let button = self.statusItem.button else { return timer.invalidate() }
                let elapsed = Date().timeIntervalSince(start)
                if elapsed < Hop.duration {
                    button.image = Artwork.statusIcon(Hop.pose(at: elapsed), height: max(18, button.bounds.height))
                } else {
                    timer.invalidate()
                    self.hopTimer = nil
                    button.image = Artwork.statusIcon()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        hopTimer = timer
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            closeStrip()
            showMenu()
        } else {
            toggleStrip(selectFirst: false, on: NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
        }
    }

    /// Everything about GhostMenu itself, from the strip's gear or a right-click on the count.
    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit GhostMenu", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }

    private func showMenu() {
        // Attached only while open, so an ordinary click still shows the strip.
        statusItem.menu = makeMenu()
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func checkForUpdates() { updater.checkForUpdates() }

    @objc private func showSettings() {
        AppWindowController.settings.show(
            content: LiveSettingsView(model: model, updater: updater, shortcutChanged: { [weak self] in
                self?.hotKey.shortcut = $0
            })
        )
    }

    private func showWelcome() {
        AppWindowController.welcome.show(content: LiveWelcomeView(model: model) { [weak self] in
            UserDefaults.standard.set(true, forKey: Self.welcomedKey)
            AppWindowController.welcome.close()
            // Shows where the ghost lives, once the click that closed the window is over.
            DispatchQueue.main.async { self?.showStrip() }
        })
    }

    // MARK: - Strip

    private func toggleStrip(selectFirst: Bool, on screen: NSScreen? = nil) {
        let isElsewhere = screen != nil && screen?.displayID != model.stripDisplay
        let wasOpen = panel != nil
        closeStrip()
        // Clicking the ghost on another display brings the strip there.
        if !wasOpen || isElsewhere { showStrip(selectFirst: selectFirst, on: screen) }
    }

    /// - Parameter screen: where the ghost was clicked, or `nil` for the display in use.
    private func showStrip(selectFirst: Bool = false, on screen: NSScreen? = nil) {
        guard panel == nil else { return }
        model.stripDisplay = (screen ?? NSScreen.main)?.displayID
        selection = selectFirst ? model.hidden.first?.id : nil
        let panel = StripPanel()
        panel.onKey = { [weak self] in self?.handleKey($0) ?? false }
        panel.onMouseDown = { [weak self] in
            guard let self else { return }
            let justClosed = lastClosed.flatMap { Date().timeIntervalSince($0.at) < 0.3 ? $0.id : nil }
            openAtMouseDown = opened?.id ?? justClosed
        }
        self.panel = panel
        render()
        panel.makeKeyAndOrderFront(nil)
        model.refresh()
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.clickedOutside() }
        }
        DispatchQueue.main.async { [weak self] in self?.statusItem.button?.highlight(self?.panel != nil) }
    }

    private func closeStrip() {
        openedTimer?.invalidate()
        openedTimer = nil
        opened = nil
        panel?.orderOut(nil)
        panel = nil
        model.stripDisplay = nil
        statusItem.button?.highlight(false)
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    private func render() {
        guard let panel else { return }
        let items = model.hidden.map { StripItem(id: $0.id, name: $0.name, icon: $0.icon) }
        if selection != StripView.menuID, !items.contains(where: { $0.id == selection }) { selection = nil }
        panel.host.rootView = StripView(
            content: model.hasAccess ? .items(items) : .needsAccess, selection: opened?.id ?? selection, isOpen: opened != nil,
            onHover: { [weak self] in self?.select($0) },
            onOpen: { [weak self] in self?.open($0) },
            onAllowAccess: { [weak self] in
                self?.closeStrip()
                self?.model.openAccessibilitySettings()
            }
        )
        place(panel)
    }

    private func place(_ panel: StripPanel) {
        guard let primary = NSScreen.screens.first, let bar = model.screen.flatMap(MenuBarModel.menuBar(on:)) else { return }
        let size = panel.host.fittingSize
        // Under the count when it can be seen, otherwise beside the notch.
        let button = ghostFrame(in: bar.frame, primary: primary)
        let canSeeButton = button.map { $0.midX > (bar.notch?.maxX ?? bar.frame.minX) && $0.midX < bar.frame.maxX } ?? false
        let anchor = canSeeButton ? button!.midX : (bar.notch?.maxX ?? bar.frame.maxX)
        let margin = StripView.sideMargin
        let x = HiddenItems.stripX(anchorMidX: anchor, width: size.width - margin * 2,
                                   screen: bar.frame.minX...bar.frame.maxX) - margin
        let top = primary.frame.maxY - bar.frame.maxY - 5
        panel.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: true)
    }

    /// Where the ghost is in one display's menu bar. The button only knows about the display
    /// in use, but macOS gives the app a window for the copy on each of the others too.
    private func ghostFrame(in bar: CGRect, primary: NSScreen) -> NSRect? {
        NSApp.windows.first { window in
            let frame = window.frame
            return window.level == .statusBar && !(window is StripPanel) && HiddenItems.isItem(
                CGRect(x: frame.minX, y: primary.frame.maxY - frame.maxY, width: frame.width, height: frame.height), barFrame: bar)
        }?.frame
    }

    private func select(_ id: String?) {
        guard selection != id else { return }
        selection = id
        render()
    }

    /// Opens an app directly beneath its icon in the strip, or closes it if it's already open.
    private func open(_ id: String) {
        let wasOpen = openAtMouseDown ?? opened?.id
        openAtMouseDown = nil
        if wasOpen == id { return closeOpened(id) }
        if id == StripView.menuID { return openMenu() }
        guard let panel, let bar = model.screen.flatMap(MenuBarModel.menuBar(on:)), let primary = NSScreen.screens.first,
              let index = model.hidden.firstIndex(where: { $0.id == id }) else { return }
        let app = model.hidden[index]
        beginOpening(id)

        let stripX = panel.frame.minX + StripView.sideMargin
        let target = AppOpener.Target(
            midX: stripX + StripView.buttonMidX(index),
            top: primary.frame.maxY - panel.frame.maxY + StripView.height,
            bar: bar.frame,
            allBars: NSScreen.screens.compactMap { MenuBarModel.menuBar(on: $0)?.frame },
            screenBottom: primary.frame.maxY - (panel.screen ?? primary).visibleFrame.minY
        )
        Task {
            if let menu = await Task.detached(priority: .userInitiated, operation: { MirroredMenu(of: app.element) }).value {
                guard opened?.id == id else { return }
                let chose = menu.show(at: NSPoint(x: stripX + StripView.buttonMinX(index), y: primary.frame.maxY - target.top - 5))
                chose ? closeStrip() : openedDidClose()
                return
            }
            let window = await AppOpener.open(app, at: target)
            guard opened?.id == id else { return }
            guard let window, !window.coversStrip else { return closeStrip() }
            opened = (id, window)
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let window = self.opened?.window else { return }
                    if let frame = AppOpener.keepInPlace(window, at: target) {
                        self.opened?.window?.frame = frame
                    } else {
                        self.openedDidClose()
                    }
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            openedTimer = timer
        }
    }

    /// Closes whatever was open and marks this as the one showing.
    private func beginOpening(_ id: String) {
        if let previous = opened?.window { Task { await AppOpener.close(previous) } }
        openedTimer?.invalidate()
        opened = (id, nil)
        render()
    }

    private func openMenu() {
        guard let panel else { return }
        beginOpening(StripView.menuID)
        let strip = Self.stripRect(panel)
        let corner = NSPoint(x: strip.maxX - StripView.menuButtonInset, y: strip.minY - 5)
        // After the click has finished, because the menu holds everything up while it's open.
        Task {
            let chose = makeMenu().popUp(positioning: nil, at: corner, in: nil)
            guard opened?.id == StripView.menuID else { return }
            chose ? closeStrip() : openedDidClose()
        }
    }

    /// Clicking an open app's icon again closes the app's window and leaves the strip.
    private func closeOpened(_ id: String) {
        guard let opened, opened.id == id else { return }
        guard let window = opened.window else { return } // Still opening.
        detach(id)
        Task { await AppOpener.close(window) }
    }

    /// The app's window or menu went away by itself. A click on the strip keeps the strip open.
    private func openedDidClose() {
        guard let id = opened?.id else { return }
        guard let panel, Self.stripRect(panel).contains(NSEvent.mouseLocation) else { return closeStrip() }
        lastClosed = (id, Date())
        detach(id)
    }

    private func detach(_ id: String) {
        openedTimer?.invalidate()
        openedTimer = nil
        opened = nil
        selection = id
        render()
        panel?.makeKey()
    }

    private static func stripRect(_ panel: NSPanel) -> NSRect {
        NSRect(x: panel.frame.minX + StripView.sideMargin, y: panel.frame.maxY - StripView.height,
               width: panel.frame.width - StripView.sideMargin * 2, height: StripView.height)
    }

    /// Using the opened app counts as a click elsewhere, but shouldn't dismiss the strip above it.
    private func clickedOutside() {
        if let opened, let height = NSScreen.screens.first?.frame.maxY {
            guard let window = opened.window else { return }
            let point = CGPoint(x: NSEvent.mouseLocation.x, y: height - NSEvent.mouseLocation.y)
            if window.frame.contains(point) { return }
        }
        closeStrip()
    }

    private func handleKey(_ key: StripPanel.Key) -> Bool {
        let ids = model.hidden.map(\.id) + [StripView.menuID]
        let index = selection.flatMap { ids.firstIndex(of: $0) }
        switch key {
        case .escape: closeStrip()
        case .open: if let selection { open(selection) }
        case .left: select(ids[((index ?? 0) - 1 + ids.count) % ids.count])
        case .right: select(ids[index.map { ($0 + 1) % ids.count } ?? 0])
        }
        return true
    }
}

/// A clear, borderless panel that takes keys without activating the app.
private final class StripPanel: NSPanel {
    enum Key { case left, right, open, escape }
    var onKey: ((Key) -> Bool)?
    var onMouseDown: (() -> Void)?
    let host = NSHostingView(rootView: StripView(content: .items([])))

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false // Drawn by the strip, so it follows the rounded shapes.
        hidesOnDeactivate = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isReleasedWhenClosed = false
        contentView = host
    }

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { onMouseDown?() }
        super.sendEvent(event)
    }

    override func keyDown(with event: NSEvent) {
        let key: Key? = switch event.keyCode {
        case 123: .left
        case 124: .right
        case 36, 49, 76: .open
        case 53: .escape
        default: nil
        }
        if let key, onKey?(key) == true { return }
        super.keyDown(with: event)
    }
}

/// The keyboard shortcut as saved. It is off until someone turns it on.
enum ShortcutSetting {
    static let enabledKey = "ShortcutEnabled", keysKey = "Shortcut"

    /// What to listen for right now, or `nil` when it's off.
    static var current: Shortcut? {
        guard UserDefaults.standard.bool(forKey: enabledKey) else { return nil }
        return UserDefaults.standard.string(forKey: keysKey).flatMap(Shortcut.init(stored:)) ?? .standard
    }
}

private struct LiveSettingsView: View {
    @ObservedObject var model: MenuBarModel
    @ObservedObject var updater: AppUpdater
    var shortcutChanged: (Shortcut?) -> Void
    @AppStorage(ShortcutSetting.enabledKey) private var shortcutEnabled = false
    @AppStorage(ShortcutSetting.keysKey) private var shortcutKeys = Shortcut.standard.stored

    var body: some View {
        SettingsView(
            launchAtLogin: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }),
            shortcutEnabled: Binding(get: { shortcutEnabled }, set: { shortcutEnabled = $0; shortcutChanged(ShortcutSetting.current) }),
            shortcut: Binding(get: { Shortcut(stored: shortcutKeys) ?? .standard },
                              set: { shortcutKeys = $0.stored; shortcutChanged(ShortcutSetting.current) }),
            isRecordingChanged: { shortcutChanged($0 ? nil : ShortcutSetting.current) },
            needsAccess: !model.hasAccess,
            openAccessibilitySettings: model.openAccessibilitySettings,
            updateControl: InfoUpdateButton(isEnabled: updater.canCheckForUpdates, action: updater.checkForUpdates)
        )
    }
}

private struct LiveWelcomeView: View {
    @ObservedObject var model: MenuBarModel
    var done: () -> Void
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        WelcomeView(
            hasAccess: model.hasAccess,
            launchAtLogin: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }),
            openAccessibilitySettings: model.openAccessibilitySettings,
            done: done
        )
        // Notices the permission soon after it's granted in System Settings.
        .onReceive(timer) { _ in if !model.hasAccess { model.check() } }
    }
}
