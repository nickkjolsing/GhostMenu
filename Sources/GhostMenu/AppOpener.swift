import AppKit
import ApplicationServices
import MenuBarCore

/// Presses a hidden item, then brings what it opened out from under the notch.
///
/// macOS opens an item's window beside the item itself, which here is out of sight.
/// Windows and popovers can be moved. Menus can't, so `MirroredMenu` handles those.
enum AppOpener {
    struct Opened: @unchecked Sendable {
        var app: HiddenApp
        var windowID: CGWindowID
        var element: AXUIElement
        var isPopover: Bool
        var frame: CGRect
        /// It was too tall to fit below the strip.
        var coversStrip: Bool

        var currentFrame: CGRect? { MenuBarScanner.appWindows(app.pid).first { $0.id == windowID }?.frame }
    }

    /// Where the strip's icon is, in the top-left coordinates that windows use.
    struct Target: Sendable {
        var midX: CGFloat
        /// The strip's bottom edge.
        var top: CGFloat
        var bar: CGRect
        /// Every display's menu bar. Apps open beside their item on the display in use.
        var allBars: [CGRect]
        var screenBottom: CGFloat
    }

    static func open(_ app: HiddenApp, at target: Target) async -> Opened? {
        let item = MenuBarScanner.frame(of: app.element)
        let itemBar = target.allBars.first { $0.contains(CGPoint(x: item.midX, y: item.midY)) } ?? target.bar
        let existing = Set(MenuBarScanner.appWindows(app.pid).map(\.id))
        // The app may not answer until what it opened has closed, so don't wait for it.
        press(app)
        // Checked every few milliseconds so the window moves before it is really seen.
        var deadline = Date().addingTimeInterval(1.5)
        var sawOrdinaryWindow = false
        while Date() < deadline {
            let added = MenuBarScanner.appWindows(app.pid).filter { !existing.contains($0.id) }
            let new = added.first { Placement.isAttached($0.frame, to: item, barFrame: itemBar) }
            if new == nil, !sawOrdinaryWindow, added.contains(where: { $0.frame.width > 200 && $0.frame.height > 200 }) {
                // Probably a regular window. Allow a moment in case it is still being positioned.
                sawOrdinaryWindow = true
                deadline = min(deadline, Date().addingTimeInterval(0.2))
            }
            if let new, let element = element(of: app.pid, at: new.frame) {
                let isPopover = MenuBarScanner.value(element, kAXRoleAttribute) == "AXPopover"
                let origin = move(element, from: new.frame, to: target, isPopover: isPopover)
                var opened = Opened(app: app, windowID: new.id, element: element, isPopover: isPopover,
                                    frame: new.frame, coversStrip: origin.y < target.top)
                opened.frame = opened.currentFrame ?? new.frame
                return opened
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return nil
    }

    /// macOS puts a popover back beside its item whenever its content changes size.
    static func keepInPlace(_ opened: Opened, at target: Target) -> CGRect? {
        guard let frame = opened.currentFrame else { return nil }
        guard opened.isPopover, abs(frame.minX - opened.frame.minX) > 2 || abs(frame.minY - opened.frame.minY) > 2 else { return frame }
        move(opened.element, from: frame, to: target, isPopover: true)
        return opened.currentFrame
    }

    /// Popovers close themselves when anything else is clicked, and pressing one that is
    /// already on its way out would open it again. So only press if it stays.
    static func close(_ opened: Opened) async {
        for _ in 0..<12 {
            if opened.currentFrame == nil { return }
            try? await Task.sleep(for: .milliseconds(25))
        }
        press(opened.app)
    }

    private static func press(_ app: HiddenApp) {
        DispatchQueue.global(qos: .userInitiated).async {
            AXUIElementPerformAction(app.element, kAXPressAction as CFString)
        }
    }

    @discardableResult
    private static func move(_ element: AXUIElement, from frame: CGRect, to target: Target, isPopover: Bool) -> CGPoint {
        var origin = Placement.origin(for: frame, midX: target.midX, top: target.top, screen: target.bar.minX...target.bar.maxX,
                                      screenBottom: target.screenBottom, isPopover: isPopover)
        if let value = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
        }
        return origin
    }

    private static func element(of pid: pid_t, at frame: CGRect) -> AXUIElement? {
        func matches(_ element: AXUIElement) -> Bool {
            let other = MenuBarScanner.frame(of: element)
            return abs(other.minX - frame.minX) <= 2 && abs(other.minY - frame.minY) <= 2
                && abs(other.width - frame.width) <= 2
        }
        let root = AXUIElementCreateApplication(pid)
        let windows: [AXUIElement] = MenuBarScanner.value(root, kAXWindowsAttribute) ?? []
        if let window = windows.first(where: matches) { return window }
        // Popovers aren't listed as windows. Find one from its contents instead.
        var hit: AXUIElement?
        AXUIElementCopyElementAtPosition(root, Float(frame.midX), Float(frame.midY), &hit)
        for _ in 0..<40 {
            guard let element = hit else { return nil }
            if MenuBarScanner.value(element, kAXRoleAttribute) == "AXPopover", matches(element) { return element }
            hit = MenuBarScanner.value(element, kAXParentAttribute)
        }
        return nil
    }
}
