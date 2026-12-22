import AppKit

// Only the background is drawn here. Finder supplies the real app and folder icons.
let size = NSSize(width: 620, height: 404)
for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width)*scale,
        pixelsHigh: Int(size.height)*scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r/255, green: g/255, blue: b/255, alpha: 1)
    }
    let ink = color(48, 41, 75), purple = color(99, 78, 146), grey = color(97, 91, 112)
    NSGradient(colors: [color(239, 235, 251), color(253, 251, 255), color(250, 243, 240)])!
        .draw(in: NSRect(origin: .zero, size: size), angle: -65)
    func center(_ t: String, _ top: CGFloat, _ font: NSFont, _ color: NSColor) {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let text = t as NSString
        let extent = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: (620-extent.width)/2, y: 404-top-extent.height/2), withAttributes: attributes)
    }
    center("伴读 · PaperAlong", 42, .systemFont(ofSize: 24, weight: .semibold), ink)
    center("Read papers with AI, not through AI.", 74, NSFont(name: "Georgia-Italic", size: 16)!, purple)
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 277, y: 219))
    arrow.line(to: NSPoint(x: 343, y: 219))
    arrow.move(to: NSPoint(x: 331, y: 231))
    arrow.line(to: NSPoint(x: 343, y: 219))
    arrow.line(to: NSPoint(x: 331, y: 207))
    arrow.lineWidth = 2.6
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    purple.setStroke()
    arrow.stroke()
    center("把「伴读」拖到右侧的「应用程序」文件夹", 302, .systemFont(ofSize: 16, weight: .medium), ink)
    center("打开伴读，拖入第一篇 PDF。", 331, .systemFont(ofSize: 14), grey)
    center("macOS 14+    ·    Apple Silicon  &  Intel", 373, .systemFont(ofSize: 12), purple)
    NSGraphicsContext.restoreGraphicsState()
    let file = URL(fileURLWithPath: scale == 1 ? "background.png" : "background@2x.png")
    try bitmap.representation(using: .png, properties: [:])!.write(to: file)
}
