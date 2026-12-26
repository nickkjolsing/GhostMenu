import Carbon.HIToolbox

/// A system-wide shortcut. Carbon hot keys need no permission and never see other keys.
@MainActor
final class HotKey {
    static let label = "⌃⌥M"
    var action: (() -> Void)?
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?

    var isEnabled = false {
        didSet {
            guard isEnabled != oldValue else { return }
            isEnabled ? register() : unregister()
        }
    }

    private func register() {
        if handler == nil {
            var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
                let hotKey = Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated { hotKey.action?() }
                return noErr
            }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        RegisterEventHotKey(UInt32(kVK_ANSI_M), UInt32(controlKey | optionKey),
                            EventHotKeyID(signature: 0x47_48_53_54, id: 1), // "GHST"
                            GetApplicationEventTarget(), 0, &reference)
    }

    private func unregister() {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
    }
}
