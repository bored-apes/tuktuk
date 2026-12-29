// Draws the app icon: ripples around a tap. Usage: icon <folder.iconset>
import AppKit

for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2),
                        (256, 1), (256, 2), (512, 1), (512, 2)] {
    let size = points * scale, s = CGFloat(size)
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                 isPlanar: false, colorSpaceName: .deviceRGB,
                                 bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
    NSColor(red: 0.09, green: 0.10, blue: 0.13, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 0.1 * s, y: 0.1 * s, width: 0.8 * s, height: 0.8 * s),
                 xRadius: 0.18 * s, yRadius: 0.18 * s).fill()
    let center = NSPoint(x: 0.5 * s, y: 0.5 * s)
    let color = NSColor(red: 1, green: 0.62, blue: 0.24, alpha: 1)
    color.setFill()
    NSBezierPath(ovalIn: NSRect(x: center.x - 0.065 * s, y: center.y - 0.065 * s,
                                width: 0.13 * s, height: 0.13 * s)).fill()
    for (ring, alpha) in [(0.14, 1.0), (0.22, 0.6), (0.30, 0.3)] {
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: ring * s, startAngle: 0, endAngle: 360)
        arc.lineWidth = 0.035 * s
        color.withAlphaComponent(alpha).setStroke()
        arc.stroke()
    }
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try! image.representation(using: .png, properties: [:])!
        .write(to: URL(fileURLWithPath: CommandLine.arguments[1] + "/" + name))
}
