import AppKit
import MenuBarCore

/// The mark: a ghost, for apps that have vanished but are still running.
enum Artwork {
    /// Draws in a 20 x 20 space with a bottom-left origin.
    static func drawMark(color: NSColor) {
        let ghost = body()
        // Cut out, so whatever is behind shows through the eyes.
        for x in [7.7, 12.3] {
            ghost.appendOval(in: NSRect(x: x - 1.15, y: 9.5, width: 2.3, height: 3.2))
        }
        ghost.windingRule = .evenOdd
        color.setFill()
        ghost.fill()
    }

    private static func body() -> NSBezierPath {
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
        return ghost
    }

    /// Asleep in a nightcap, for when nothing is hidden.
    static func sleepingIcon(height: CGFloat) -> NSImage {
        // The part of the drawing space it covers; the cap reaches above the ghost.
        let bounds = NSRect(x: 2.4, y: 2.2, width: 20.2, height: 20.8)
        let scale = height / bounds.height
        let image = NSImage(size: NSSize(width: (bounds.width * scale).rounded(.up), height: height), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -bounds.minX, y: -bounds.minY)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            NSColor.black.set()
            body().fill()
            let cap = NSBezierPath()
            cap.move(to: NSPoint(x: 2.6, y: 13.6))
            cap.curve(to: NSPoint(x: 13, y: 23), controlPoint1: NSPoint(x: 3.4, y: 19.1), controlPoint2: NSPoint(x: 8, y: 23.2))
            cap.curve(to: NSPoint(x: 20.4, y: 16.2), controlPoint1: NSPoint(x: 17.2, y: 22.8), controlPoint2: NSPoint(x: 20, y: 20))
            cap.curve(to: NSPoint(x: 15.6, y: 17.2), controlPoint1: NSPoint(x: 18.8, y: 17.7), controlPoint2: NSPoint(x: 17, y: 18))
            cap.curve(to: NSPoint(x: 17.4, y: 13.6), controlPoint1: NSPoint(x: 16.6, y: 16.2), controlPoint2: NSPoint(x: 17.1, y: 15))
            cap.close()
            cap.fill()
            // Erased rather than painted, so the gaps match any menu bar.
            context.setBlendMode(.clear)
            cap.lineWidth = 1.1
            cap.lineJoinStyle = .round
            cap.stroke()
            let eyes = NSBezierPath()
            for x in [6.3, 10.9] {
                eyes.move(to: NSPoint(x: x, y: 9.6))
                eyes.curve(to: NSPoint(x: x + 2.8, y: 9.6), controlPoint: NSPoint(x: x + 1.4, y: 8.3))
            }
            eyes.lineWidth = 1.05
            eyes.lineCapStyle = .round
            eyes.stroke()
            context.setBlendMode(.normal)
            NSBezierPath(ovalIn: NSRect(x: 18.4, y: 13.1, width: 3.8, height: 3.8)).fill()
            context.endTransparencyLayer()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Trimmed to the ghost's width, since space in the menu bar is what's scarce.
    /// - Parameter height: the menu bar's height during a hop, which needs the headroom.
    static func statusIcon(_ pose: Hop.Pose = .init(), height: CGFloat = 18) -> NSImage {
        let image = NSImage(size: NSSize(width: 14, height: height), flipped: false) { rect in
            let ground = rect.midY - 9 + 2.4
            let headroom = min(5, max(0, rect.height / 2 - 9))
            let transform = NSAffineTransform()
            // Jumps as high as the bar allows, and stretches from the feet up.
            transform.translateX(by: rect.midX, yBy: ground + CGFloat(pose.lift) * headroom)
            transform.scaleX(by: pose.width * 0.9, yBy: pose.height * 0.9)
            transform.translateX(by: -10, yBy: -2.4 / 0.9)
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
