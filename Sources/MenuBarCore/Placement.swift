import CoreGraphics

/// Where a hidden app's window goes once it opens. Coordinates have a top-left origin.
public enum Placement {
    /// Whether a new window belongs under the menu bar item, rather than being an ordinary
    /// window the app chose to open elsewhere. Those are left alone.
    public static func isAttached(_ window: CGRect, to item: CGRect, barFrame: CGRect) -> Bool {
        window.width > 40 && window.height > 40
            && window.minY >= barFrame.minY && window.minY <= barFrame.maxY + 24
            && window.minX - 40 <= item.midX && window.maxX + 40 >= item.midX
    }

    /// Centers a window under an icon, keeping it on screen.
    /// - Parameter isPopover: popover frames already include room for their arrow and shadow.
    public static func origin(for window: CGRect, midX: CGFloat, top: CGFloat, screen: ClosedRange<CGFloat>,
                              screenBottom: CGFloat, isPopover: Bool) -> CGPoint {
        let x = HiddenItems.stripX(anchorMidX: midX, width: window.width, screen: screen, margin: isPopover ? 0 : 8)
        let y = isPopover ? top : top + 5
        // A window too tall to fit lower down keeps its height on screen, and covers the strip.
        return CGPoint(x: x, y: y + window.height > screenBottom ? min(window.minY, y) : y)
    }
}
