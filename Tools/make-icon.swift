// Draws the app icon and writes every size the asset catalog needs.
// Usage: swift Tools/make-icon.swift App/Assets.xcassets/AppIcon.appiconset
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])

func render(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(pixels)
    let inset = s * 0.1
    let tile = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let shape = NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.225, yRadius: tile.width * 0.225)

    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = s * 0.03
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    NSColor.black.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(colors: [NSColor(red: 0.42, green: 0.36, blue: 0.96, alpha: 1),
                        NSColor(red: 0.16, green: 0.56, blue: 0.98, alpha: 1)])!.draw(in: shape, angle: -60)

    func symbol(_ name: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, center: NSPoint) {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
            .applying(.init(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { return }
        let rect = NSRect(x: center.x - image.size.width / 2, y: center.y - image.size.height / 2,
                          width: image.size.width, height: image.size.height)
        image.draw(in: rect)
    }
    symbol("envelope.fill", size: s * 0.36, weight: .medium, color: .white, center: NSPoint(x: s * 0.5, y: s * 0.5))
    let badge = NSPoint(x: s * 0.685, y: s * 0.345)
    let ring = s * 0.135
    NSColor(red: 0.2, green: 0.5, blue: 0.97, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: badge.x - ring, y: badge.y - ring, width: ring * 2, height: ring * 2)).fill()
    let dot = s * 0.105
    NSColor(red: 0.2, green: 0.82, blue: 0.47, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: badge.x - dot, y: badge.y - dot, width: dot * 2, height: dot * 2)).fill()
    symbol("checkmark", size: s * 0.1, weight: .heavy, color: .white, center: badge)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for (points, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
    for scale in scales {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try render(points * scale).write(to: out.appendingPathComponent(name))
        images.append(["size": "\(points)x\(points)", "idiom": "mac", "filename": name, "scale": "\(scale)x"])
    }
}
let contents: [String: Any] = ["images": images, "info": ["version": 1, "author": "xcode"]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: out.appendingPathComponent("Contents.json"))
