import CoreGraphics

/// A menu bar item's window. macOS keeps drawing-order windows for items it has no room to show.
public struct BarWindow: Equatable, Sendable {
    public var frame: CGRect
    public var isOnScreen: Bool

    public init(frame: CGRect, isOnScreen: Bool) {
        self.frame = frame
        self.isOnScreen = isOnScreen
    }
}

/// Decides which menu bar items the notch has swallowed. Coordinates have a top-left origin.
public enum HiddenItems {
    /// Items sit at the top of a display and are about as tall as its menu bar. Anything
    /// else at this window level is a panel, a popover, or an empty placeholder.
    public static func isItem(_ frame: CGRect, barFrame: CGRect) -> Bool {
        frame.width > 1 && frame.width < barFrame.width / 2
            && abs(frame.minY - barFrame.minY) <= 2
            && frame.height > 10 && frame.height <= barFrame.height + 4
            && frame.maxX > barFrame.minX && frame.minX < barFrame.maxX
    }

    /// Whether an app's menu bar item is out of sight.
    /// - Parameter notch: the camera housing, or `nil` on a display without one.
    public static func isHidden(_ item: CGRect, windows: [BarWindow], barFrame: CGRect, notch: CGRect?) -> Bool {
        guard item.width > 1 else { return false }
        let match = windows
            .filter { isItem($0.frame, barFrame: barFrame) && abs($0.frame.midX - item.midX) <= 8 }
            .min { abs($0.frame.midX - item.midX) < abs($1.frame.midX - item.midX) }
        if let match { return !match.isOnScreen }
        // Without a window to consult, trust geometry: any overlap with the notch is unusable.
        guard let notch else { return false }
        return item.maxX > notch.minX && item.minX < notch.maxX
    }

    /// What to call an item. Apps with several items, such as system monitors, need telling apart.
    public static func name(app: String?, label: String?, hasSiblings: Bool) -> String {
        guard let app, !app.isEmpty else { return label ?? "Unknown app" }
        guard hasSiblings, let label, label != app else { return app }
        return "\(app) · \(label)"
    }

    /// Which items are drawn, from left to right. Unlike frames, this ignores items that
    /// merely change width, such as a live network speed.
    public static func visibility(_ windows: [BarWindow], barFrame: CGRect) -> [Bool] {
        windows.filter { isItem($0.frame, barFrame: barFrame) }
            .sorted { $0.frame.minX < $1.frame.minX }
            .map(\.isOnScreen)
    }

    /// Where the strip's left edge goes: centered on its anchor, but always fully on screen.
    public static func stripX(anchorMidX: CGFloat, width: CGFloat, screen: ClosedRange<CGFloat>, margin: CGFloat = 8) -> CGFloat {
        min(max(anchorMidX - width / 2, screen.lowerBound + margin), screen.upperBound - width - margin)
    }
}
