// Compiled together with Sources/GhostMenu/Artwork.swift by build.sh.
import AppKit

@main
struct MakeIcon {
    static func main() throws {
        let root = URL(fileURLWithPath: "build/AppIcon.iconset", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = size * scale
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                Artwork.drawAppIcon(side: CGFloat(pixels))
                let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
                try rep.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent(name))
            }
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
        task.arguments = ["-c", "icns", root.path, "-o", "build/AppIcon.icns"]
        try task.run()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { exit(1) }
    }
}
