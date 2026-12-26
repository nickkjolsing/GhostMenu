import AppKit
import Carbon.HIToolbox
import MenuBarCore

/// A system-wide shortcut. Carbon hot keys need no permission and never see other keys.
@MainActor
final class HotKey {
    var action: (() -> Void)?
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// The shortcut to listen for, or `nil` for none.
    var shortcut: Shortcut? {
        didSet {
            guard shortcut != oldValue else { return }
            if let reference { UnregisterEventHotKey(reference) }
            reference = nil
            if let shortcut { register(shortcut) }
        }
    }

    private func register(_ shortcut: Shortcut) {
        if handler == nil {
            var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
                let hotKey = Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated { hotKey.action?() }
                return noErr
            }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers,
                            EventHotKeyID(signature: 0x47_48_53_54, id: 1), // "GHST"
                            GetApplicationEventTarget(), 0, &reference)
    }
}

extension Shortcut {
    init(_ event: NSEvent) {
        let flags: [(NSEvent.ModifierFlags, UInt32)] = [(.command, Self.command), (.shift, Self.shift),
                                                        (.option, Self.option), (.control, Self.control)]
        self.init(keyCode: UInt32(event.keyCode),
                  modifiers: flags.filter { event.modifierFlags.contains($0.0) }.reduce(0) { $0 | $1.1 })
    }

    var label: String { symbols + Self.keyName(keyCode) }

    /// Whether macOS itself has this combination, such as ⌘Space for Spotlight.
    var isUsedByMacOS: Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return keys.contains {
            $0[kHISymbolicHotKeyEnabled] as? Bool == true && $0[kHISymbolicHotKeyCode] as? UInt32 == keyCode
                && ($0[kHISymbolicHotKeyModifiers] as? UInt32).map { $0 & 0x1F00 } == modifiers
        }
    }

    /// What's printed on the key, for the keyboard layout in use.
    private static func keyName(_ code: UInt32) -> String {
        let named: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7",
            kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14",
            kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
        ]
        if let name = named[Int(code)] { return name }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "Key \(code)" }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes {
            UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code), UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &characters)
        }
        guard status == noErr, length > 0 else { return "Key \(code)" }
        return String(utf16CodeUnits: characters, count: length).uppercased()
    }
}
