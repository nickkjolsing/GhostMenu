/// A key combination, in the key codes and modifier flags that Carbon hot keys use.
public struct Shortcut: Equatable, Sendable {
    public static let command: UInt32 = 0x100, shift: UInt32 = 0x200, option: UInt32 = 0x800, control: UInt32 = 0x1000
    /// Control-Option-M.
    public static let standard = Shortcut(keyCode: 46, modifiers: control | option)
    private static let functionKeys: Set<UInt32> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]

    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Reads back `stored`.
    public init?(stored: String) {
        let parts = stored.split(separator: "-").compactMap { UInt32($0) }
        guard parts.count == 2 else { return nil }
        self.init(keyCode: parts[0], modifiers: parts[1])
        guard isAllowed else { return nil }
    }

    public var stored: String { "\(keyCode)-\(modifiers)" }

    /// In the order macOS writes them.
    public var symbols: String {
        [(Self.control, "⌃"), (Self.option, "⌥"), (Self.shift, "⇧"), (Self.command, "⌘")]
            .filter { modifiers & $0.0 != 0 }.map(\.1).joined()
    }

    /// It works in every app, so it mustn't take over typing or everyday shortcuts such as ⌘C.
    public var isAllowed: Bool {
        Self.functionKeys.contains(keyCode) || symbols.count >= 2 && modifiers & (Self.command | Self.control) != 0
    }
}
