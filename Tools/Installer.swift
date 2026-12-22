import AppKit

let preview = CommandLine.arguments.contains("--preview")
for scale in 1...2 {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 660 * scale, pixelsHigh: 372 * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = NSSize(width: 660, height: 372)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ bold: Bool = false) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: bold ? .bold : .regular),
            .foregroundColor: NSColor(white: bold ? 0.09 : 0.40, alpha: 1)
        ]
        let bounds = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: x - bounds.width/2, y: 372 - y - bounds.height/2), withAttributes: attributes)
    }
    let rect = NSRect(x: 0, y: 0, width: 660, height: 372)
    NSGradient(starting: NSColor(srgbRed: 0.976, green: 0.975, blue: 0.982, alpha: 1),
               ending: NSColor(srgbRed: 0.937, green: 0.929, blue: 0.955, alpha: 1))!.draw(in: rect, angle: -50)
    label("Install AI Usage", 330, 62, 23, true)
    label("Drag AI Usage to Applications", 330, 92, 15)
    let arrow = NSBezierPath()
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.lineWidth = 2.25
    arrow.move(to: NSPoint(x: 308, y: 142))
    arrow.line(to: NSPoint(x: 352, y: 142))
    arrow.move(to: NSPoint(x: 342, y: 152))
    arrow.line(to: NSPoint(x: 352, y: 142))
    arrow.line(to: NSPoint(x: 342, y: 132))
    NSColor(white: 0.55, alpha: 1).setStroke()
    arrow.stroke()
    if preview {
        let folder = "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/ApplicationsFolderIcon.icns"
        for (x, path, title) in [(205, "Resources/AppIcon.icns", "AI Usage"), (455, folder, "Applications")] {
            NSImage(contentsOfFile: path)?.draw(in: NSRect(x: x - 64, y: 78, width: 128, height: 128))
            label(title, CGFloat(x), 312, 13)
        }
    }
    let name = preview ? "preview" : "background"
    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/\(name)-\(scale).png"))
}
