// Draws the app icon: a waveform on a saffron-to-indigo square. Run by build-app.sh.
import AppKit

let out = CommandLine.arguments[1]
let sizes = [16, 32, 64, 128, 256, 512, 1024]
for px in sizes {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.1
    let rect = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let shape = NSBezierPath(roundedRect: rect, xRadius: s * 0.18, yRadius: s * 0.18)
    NSGradient(colors: [NSColor(red: 0.98, green: 0.55, blue: 0.20, alpha: 1),
                        NSColor(red: 0.30, green: 0.22, blue: 0.75, alpha: 1)])!.draw(in: shape, angle: -60)
    NSColor.white.setFill()
    let bars: [CGFloat] = [0.28, 0.55, 0.85, 0.55, 0.28]
    let barW = rect.width * 0.09, gap = rect.width * 0.06
    let total = barW * 5 + gap * 4
    for (i, h) in bars.enumerated() {
        let bh = rect.height * 0.62 * h
        let r = NSRect(x: rect.midX - total / 2 + CGFloat(i) * (barW + gap), y: rect.midY - bh / 2, width: barW, height: bh)
        NSBezierPath(roundedRect: r, xRadius: barW / 2, yRadius: barW / 2).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    let data = rep.representation(using: .png, properties: [:])!
    for (name, want) in [("icon_\(px)x\(px).png", px), ("icon_\(px/2)x\(px/2)@2x.png", px)] where want >= 32 || name.hasPrefix("icon_16x16.png") {
        if name.contains("@2x") && px / 2 < 16 { continue }
        try! data.write(to: URL(fileURLWithPath: out).appendingPathComponent(name))
    }
}
