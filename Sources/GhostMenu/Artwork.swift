import AppKit

/// The mark: a ghost, for apps that have vanished but are still running.
enum Artwork {
    /// Draws in a 20 x 20 space with a bottom-left origin.
    static func drawMark(color: NSColor) {
        let ghost = NSBezierPath()
        ghost.move(to: NSPoint(x: 3.1, y: 4.7))
        ghost.line(to: NSPoint(x: 3.1, y: 11))
        ghost.appendArc(withCenter: NSPoint(x: 10, y: 11), radius: 6.9, startAngle: 180, endAngle: 0, clockwise: true)
        ghost.line(to: NSPoint(x: 16.9, y: 4.7))
        // The hem: three scallops, right to left.
        for right in [16.9, 12.3, 7.7] {
            ghost.curve(to: NSPoint(x: right - 4.6, y: 4.7), controlPoint1: NSPoint(x: right, y: 2),
                        controlPoint2: NSPoint(x: right - 4.6, y: 2))
        }
        ghost.close()
        // Cut out, so whatever is behind shows through the eyes.
        for x in [7.7, 12.3] {
            ghost.appendOval(in: NSRect(x: x - 1.15, y: 9.5, width: 2.3, height: 3.2))
        }
        ghost.windingRule = .evenOdd
        color.setFill()
        ghost.fill()
    }

    /// Trimmed to the ghost's width, since space in the menu bar is what's scarce.
    static func statusIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 14, height: 18), flipped: false) { rect in
            let transform = NSAffineTransform()
            transform.translateX(by: rect.midX - 9, yBy: 0)
            transform.scale(by: rect.height / 20)
            transform.concat()
            drawMark(color: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "GhostMenu"
        return image
    }

    /// The app icon tile, on the macOS icon grid.
    static func drawAppIcon(side: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let transform = NSAffineTransform()
        transform.scale(by: side / 1024)
        transform.concat()
        let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
        shadow.shadowOffset = NSSize(width: 0, height: -10 * side / 1024)
        shadow.shadowBlurRadius = 22 * side / 1024
        shadow.set()
        NSColor(white: 0.05, alpha: 1).setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting: NSColor(red: 0.20, green: 0.21, blue: 0.23, alpha: 1),
                   ending: NSColor(white: 0.05, alpha: 1))!.draw(in: tile, angle: -90)
        // A faint rim, so the tile keeps its shape on a dark background.
        NSColor(white: 1, alpha: 0.16).setStroke()
        let rim = NSBezierPath(roundedRect: NSRect(x: 103, y: 103, width: 818, height: 818), xRadius: 182, yRadius: 182)
        rim.lineWidth = 6
        rim.stroke()
        let mark = NSAffineTransform()
        mark.translateX(by: 232, yBy: 225)
        mark.scale(by: 28)
        mark.concat()
        drawMark(color: .white)
    }
}
