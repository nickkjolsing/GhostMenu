import AppKit
import ApplicationServices
import MenuBarCore

/// Reads the menu bar. Window positions need no permission; app names need Accessibility.
enum MenuBarScanner {
    struct Extra: @unchecked Sendable {
        var element: AXUIElement
        var app: NSRunningApplication
        /// Position among the app's own items, which stays put as the menu bar shifts.
        var index: Int
        var hasSiblings: Bool
        var frame: CGRect
        var label: String?
    }

    static func windows() -> [BarWindow] {
        let level = Int(CGWindowLevelForKey(.statusWindow))
        let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == level,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return BarWindow(frame: frame, isOnScreen: info[kCGWindowIsOnscreen as String] as? Bool ?? false)
        }
    }

    static func appWindows(_ pid: pid_t) -> [(id: CGWindowID, frame: CGRect)] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard info[kCGWindowOwnerPID as String] as? pid_t == pid,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return (id, frame)
        }
    }

    static func extras() -> [Extra] {
        NSWorkspace.shared.runningApplications.flatMap { app -> [Extra] in
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root, 0.25)
            guard let bar: AXUIElement = value(root, "AXExtrasMenuBar"),
                  let items: [AXUIElement] = value(bar, kAXChildrenAttribute) else { return [] }
            return items.enumerated().map { index, item in
                let labels: [String?] = [kAXDescriptionAttribute, kAXTitleAttribute, kAXHelpAttribute].map { value(item, $0) }
                return Extra(element: item, app: app, index: index, hasSiblings: items.count > 1,
                             frame: frame(of: item), label: labels.lazy.compactMap { $0 }.first { !$0.isEmpty })
            }
        }
    }

    static func value<T>(_ element: AXUIElement, _ name: String) -> T? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result as? T
    }

    static func frame(of element: AXUIElement) -> CGRect {
        var origin = CGPoint.zero, size = CGSize.zero
        if let raw: AXValue = value(element, kAXPositionAttribute) { AXValueGetValue(raw, .cgPoint, &origin) }
        if let raw: AXValue = value(element, kAXSizeAttribute) { AXValueGetValue(raw, .cgSize, &size) }
        return CGRect(origin: origin, size: size)
    }
}
