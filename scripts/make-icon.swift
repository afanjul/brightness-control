// Draws Resources/AppIcon.icns. Run from the repository root: swift scripts/make-icon.swift
import AppKit

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

    func color(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    func round(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    }

    // Tile, stand, bezel and screen.
    NSGradient(starting: color(0x1B2145), ending: color(0x46528F))!
        .draw(in: round(NSRect(x: 100, y: 100, width: 824, height: 824), 185), angle: 90)
    color(0xD5DAEC).setFill()
    NSRect(x: 462, y: 262, width: 100, height: 100).fill()
    round(NSRect(x: 372, y: 236, width: 280, height: 44), 22).fill()
    round(NSRect(x: 212, y: 340, width: 600, height: 424), 48).fill()
    let screen = round(NSRect(x: 240, y: 368, width: 544, height: 368), 26)
    color(0x10142B).setFill()
    screen.fill()

    // Lit half of the screen.
    NSGraphicsContext.saveGraphicsState()
    screen.addClip()
    NSGradient(starting: color(0xFF9F1C), ending: color(0xFFD35C))!
        .draw(in: NSRect(x: 512, y: 368, width: 272, height: 368), angle: 90)
    NSGraphicsContext.restoreGraphicsState()

    // Sun, with its colours swapped across the split.
    func sun(_ tint: NSColor, _ clip: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: clip).addClip()
        tint.set()
        let center = NSPoint(x: 512, y: 552)
        NSBezierPath(ovalIn: NSRect(x: center.x - 62, y: center.y - 62, width: 124, height: 124)).fill()
        for i in 0..<8 {
            let angle = CGFloat(i) * .pi / 4 + .pi / 8
            let ray = NSBezierPath()
            ray.lineWidth = 26
            ray.lineCapStyle = .round
            ray.move(to: NSPoint(x: center.x + cos(angle) * 98, y: center.y + sin(angle) * 98))
            ray.line(to: NSPoint(x: center.x + cos(angle) * 132, y: center.y + sin(angle) * 132))
            ray.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
    sun(color(0xFFC145), NSRect(x: 240, y: 368, width: 272, height: 368))
    sun(color(0x10142B), NSRect(x: 512, y: 368, width: 272, height: 368))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(getpid()).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(tool.terminationStatus)
