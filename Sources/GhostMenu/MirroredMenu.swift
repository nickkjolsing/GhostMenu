import AppKit
import ApplicationServices

/// A copy of a hidden app's menu that can open anywhere. Choosing an item presses the original.
struct MirroredMenu: @unchecked Sendable {
    private struct Entry {
        var element: AXUIElement
        var title: String
        var isEnabled: Bool
        var mark: String?
        var key: String
        var modifiers: NSEvent.ModifierFlags
        var submenu: [Entry]?
        var isSeparator: Bool { title.isEmpty }
    }

    private var entries: [Entry]

    /// `nil` when the item has no menu, or has one that a copy couldn't show faithfully,
    /// such as a menu with sliders. Those open in their usual place instead.
    init?(of item: AXUIElement) {
        guard let menu = Self.menu(in: item), let entries = Self.read(menu, depth: 0) else { return nil }
        self.entries = entries
    }

    private static func menu(in element: AXUIElement) -> AXUIElement? {
        let children: [AXUIElement] = MenuBarScanner.value(element, kAXChildrenAttribute) ?? []
        return children.first { MenuBarScanner.value($0, kAXRoleAttribute) == kAXMenuRole }
    }

    private static func read(_ menu: AXUIElement, depth: Int) -> [Entry]? {
        let items: [AXUIElement] = MenuBarScanner.value(menu, kAXChildrenAttribute) ?? []
        guard !items.isEmpty, depth < 4 else { return nil }
        var entries: [Entry] = []
        for item in items {
            // An alternate, shown only while a modifier key is held, points to another item.
            let primary: AXUIElement? = MenuBarScanner.value(item, kAXMenuItemPrimaryUIElementAttribute)
            if let primary, !CFEqual(primary, item) { continue }
            let title: String = MenuBarScanner.value(item, kAXTitleAttribute) ?? ""
            let isEnabled: Bool = MenuBarScanner.value(item, kAXEnabledAttribute) ?? false
            let children: [AXUIElement] = MenuBarScanner.value(item, kAXChildrenAttribute) ?? []
            var submenu: [Entry]?
            if let child = Self.menu(in: item) {
                guard let read = read(child, depth: depth + 1) else { return nil }
                submenu = read
            } else if !children.isEmpty {
                return nil // A custom view.
            }
            if title.isEmpty && (isEnabled || submenu != nil) { return nil }
            let flags: Int = MenuBarScanner.value(item, kAXMenuItemCmdModifiersAttribute) ?? 0
            var modifiers: NSEvent.ModifierFlags = flags & 8 == 0 ? .command : []
            if flags & 1 != 0 { modifiers.insert(.shift) }
            if flags & 2 != 0 { modifiers.insert(.option) }
            if flags & 4 != 0 { modifiers.insert(.control) }
            entries.append(Entry(element: item, title: title, isEnabled: isEnabled,
                                 mark: MenuBarScanner.value(item, kAXMenuItemMarkCharAttribute),
                                 key: (MenuBarScanner.value(item, kAXMenuItemCmdCharAttribute) ?? "").lowercased(),
                                 modifiers: modifiers, submenu: submenu))
        }
        return entries.contains { !$0.isSeparator } ? entries : nil
    }

    /// Shows the menu and returns once it has closed, with whether an item was chosen.
    /// - Parameter topLeft: in AppKit's screen coordinates.
    @MainActor
    func show(at topLeft: NSPoint) -> Bool {
        Self.makeMenu(entries).popUp(positioning: nil, at: topLeft, in: nil)
    }

    @MainActor
    private static func makeMenu(_ entries: [Entry]) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for entry in entries {
            guard !entry.isSeparator else {
                menu.addItem(.separator())
                continue
            }
            let item = NSMenuItem(title: entry.title, action: #selector(MenuTarget.choose), keyEquivalent: entry.key)
            item.keyEquivalentModifierMask = entry.modifiers
            item.isEnabled = entry.isEnabled
            item.state = switch entry.mark { case nil, "": .off; case "-", "–", "—": .mixed; default: .on }
            if let submenu = entry.submenu {
                item.action = nil
                item.submenu = makeMenu(submenu)
            } else {
                let target = MenuTarget(entry.element)
                item.target = target
                item.representedObject = target // Menu items don't keep their targets alive.
            }
            menu.addItem(item)
        }
        return menu
    }
}

private final class MenuTarget: NSObject, @unchecked Sendable {
    private let element: AXUIElement
    init(_ element: AXUIElement) { self.element = element }

    @objc func choose() {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            AXUIElementPerformAction(element, kAXPressAction as CFString)
        }
    }
}
