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
            // By its middle, as the last item can reach a little way onto the next display.
            && frame.midX > barFrame.minX && frame.midX < barFrame.maxX
    }

    /// Whether an app's menu bar item is out of sight.
    /// - Parameters:
    ///   - notch: the camera housing, or `nil` on a display without one.
    ///   - otherBars: the menu bars of the other displays. Apps report where an item is on the
    ///     display in use, which may not be the one that hides it.
    public static func isHidden(_ item: CGRect, windows: [BarWindow], barFrame: CGRect, notch: CGRect?,
                                otherBars: [CGRect] = []) -> Bool {
        guard item.width > 1 else { return false }
        if let other = otherBars.first(where: { $0.contains(CGPoint(x: item.midX, y: item.midY)) }) {
            let shown = items(windows, in: other), wanted = items(windows, in: barFrame)
            guard let index = closest(to: item, in: shown), let match = pairs(shown, wanted)[index] else { return false }
            return !wanted[match].isOnScreen
        }
        let items = items(windows, in: barFrame)
        if let index = closest(to: item, in: items) { return !items[index].isOnScreen }
        // Without a window to consult, trust geometry: any overlap with the notch is unusable.
        guard let notch else { return false }
        return item.maxX > notch.minX && item.minX < notch.maxX
    }

    /// A display's items, from right to left, which is the end that lines up between displays.
    private static func items(_ windows: [BarWindow], in barFrame: CGRect) -> [BarWindow] {
        windows.filter { isItem($0.frame, barFrame: barFrame) }.sorted { $0.frame.minX > $1.frame.minX }
    }

    private static func closest(to item: CGRect, in items: [BarWindow]) -> Int? {
        items.indices.filter { abs(items[$0].frame.midX - item.midX) <= 8 }
            .min { abs(items[$0].frame.midX - item.midX) < abs(items[$1].frame.midX - item.midX) }
    }

    /// Finds the same items on another display. Every display has a copy of each, as wide as
    /// the others, but not always in the same order: macOS moves hidden ones out of the way.
    static func pairs(_ source: [BarWindow], _ target: [BarWindow]) -> [Int: Int] {
        var pairs: [Int: Int] = [:]
        var free = Array(target.indices)
        for index in source.indices {
            guard let match = free.firstIndex(where: { abs(target[$0].frame.width - source[index].frame.width) < 1 }) else { continue }
            pairs[index] = free.remove(at: match)
        }
        // Whatever changed width between the two being drawn is still in order.
        for (index, match) in zip(source.indices.filter { pairs[$0] == nil }, free) { pairs[index] = match }
        return pairs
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
