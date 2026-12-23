// Run from the repository root with swift Tools/ReadmeCards.swift.
// The panels and widget use the same sample accounts as the preview tests.
import AppKit

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

let images = URL(fileURLWithPath: "docs/images", isDirectory: true)
let white = 0xffffff
let width: CGFloat = 600, height: CGFloat = 342

struct Canvas {
    let h: CGFloat
    func rect(_ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ height: CGFloat) -> NSRect {
        NSRect(x: x, y: h - top - height, width: w, height: height)
    }

    func box(_ bounds: NSRect, _ radius: CGFloat, _ fill: NSColor) {
        fill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    }

    func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat,
              _ weight: NSFont.Weight = .bold, _ ink: Int = white, max: CGFloat = 540) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color(ink)
        ]
        let bounds = s.size(withAttributes: attributes)
        precondition(bounds.width <= max, "Text too wide: \(s)")
        s.draw(at: .init(x: x, y: h - y - bounds.height), withAttributes: attributes)
    }

    func panel(_ name: String, _ area: NSRect, radius: CGFloat, angle: CGFloat = 0) {
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: area.midX, yBy: area.midY)
        transform.rotate(byDegrees: angle)
        transform.translateX(by: -area.midX, yBy: -area.midY)
        transform.concat()
        let shadow = NSShadow()
        shadow.shadowOffset = .init(width: 0, height: -12)
        shadow.shadowBlurRadius = 30
        shadow.shadowColor = color(0x040626, 0.48)
        shadow.set()
        let border = NSBezierPath(roundedRect: area, xRadius: radius, yRadius: radius)
        color(0x151925).setFill()
        border.fill()
        NSShadow().set()
        border.addClip()
        let image = NSImage(contentsOf: images.appendingPathComponent(name + ".png"))!
        image.draw(in: area)
        color(white, 0.28).setStroke()
        border.lineWidth = 2
        border.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }
}

func card(_ name: String, _ colors: [Int], hero: Bool = false, draw: (Canvas) -> Void) throws {
    let w: CGFloat = hero ? 1200 : width, h: CGFloat = hero ? 528 : height
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * 1.5), pixelsHigh: Int(h * 1.5),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = NSSize(width: w, height: h)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let canvas = Canvas(h: h), bounds = canvas.rect(0, 0, w, h)
    NSBezierPath(roundedRect: bounds, xRadius: 22, yRadius: 22).addClip()
    NSGradient(colors: colors.map { color($0) })!.draw(in: bounds, angle: 338)
    // Sweep the light across the lower edge and up behind the panels.
    for i in 0..<4 {
        let edge = NSBezierPath()
        let y = h * CGFloat(i) * 0.102
        edge.move(to: .init(x: -w * 0.1, y: -y + h * 0.29))
        edge.curve(to: .init(x: w * 1.12, y: h * 1.32 - y),
                   controlPoint1: .init(x: w * 0.68, y: -h * 0.30 + y / 2),
                   controlPoint2: .init(x: w * 0.48 + y, y: h - y))
        edge.line(to: .init(x: w * 1.12, y: -h))
        edge.line(to: .init(x: -w * 0.1, y: -h))
        edge.close()
        NSGradient(starting: color(colors.last!, 0.12), ending: color(colors.first!, 0.72))!.draw(in: edge, angle: 270)
        color(white, 0.13).setStroke()
        edge.stroke()
    }
    draw(canvas)
    try bitmap.representation(using: .png, properties: [:])!.write(to: images.appendingPathComponent(name + ".png"))
}

for lang in ["en", "ru"] {
    func t(_ en: String, _ ru: String) -> String { lang == "en" ? en : ru }
    try card("\(lang)-overview", [0x111635, 0x233d9b, 0x596df6, 0xff9568], hero: true) { c in
        c.text("CURSOR   /   CODEX", 58, 88, 21, .heavy, 0xffb77d)
        c.text(t("Know your", "Лимиты"), 55, 134, 74)
        c.text(t("limits.", "под рукой."), 55, 212, 74)
        c.text("macOS  +  Windows 11", 59, 327, 30, .medium, 0xd7e6ff)
        c.panel("\(lang)-cursor", c.rect(517, 53, 328, 368), radius: 17, angle: 5)
        c.panel("\(lang)-codex-dark", c.rect(817, 94, 326, 544), radius: 17, angle: -5)
    }
    try card("\(lang)-taskbar", [0x102352, 0x1253cc, 0x51d5ff]) { c in
        c.text("WINDOWS 11", 34, 30, 17, .heavy, 0x99ecff)
        c.text(t("Right on the taskbar", "Прямо на панели задач"), 32, 60, 39)
        c.text(t("Pin one service or both.", "Один сервис или оба сразу."), 34, 119, 25, .medium)
        c.box(c.rect(0, 252, 600, 90), 0, color(0x101727, 0.94))
        c.box(c.rect(18, 265, 348, 64), 10, color(white, 0.08))
        for (name, x) in [("cursor", CGFloat(36)), ("codex", CGFloat(176))] {
            let svg = try! String(contentsOfFile: "Resources/\(name).svg", encoding: .utf8)
            let icon = NSImage(data: Data(svg.replacingOccurrences(of: "#000", with: "#fff").utf8))!
            icon.draw(in: c.rect(x, 281, 32, 32))
        }
        c.text(t("42.6%", "42,6%"), 78, 279, 27, .semibold)
        c.text("64% · 32%", 216, 279, 27, .semibold)
        for x in [490, 512] {
            for y in [276, 298] { c.box(c.rect(CGFloat(x), CGFloat(y), 20, 20), 1, color(0x52c8ff)) }
        }
        c.box(c.rect(558, 271, 110, 52), 26, color(white, 0.12))
        let line = NSBezierPath()
        line.move(to: .init(x: 450, y: 187))
        line.curve(to: .init(x: 328, y: 82), controlPoint1: .init(x: 447, y: 122), controlPoint2: .init(x: 408, y: 103))
        line.lineWidth = 5
        line.lineCapStyle = .round
        NSColor.white.setStroke()
        line.stroke()
        c.box(c.rect(316, 248, 24, 24), 12, .white)
    }
    try card("\(lang)-desktop", [0x052a32, 0x077575, 0x64e4b7]) { c in
        c.text("macOS  ·  WIDGETKIT", 34, 30, 17, .heavy, 0x94ffe0)
        c.text(t("On your desktop", "На рабочем столе"), 32, 60, 39)
        c.panel("\(lang)-widget-medium", c.rect(101, 129, 398, 186), radius: 24)
    }
    try card("\(lang)-balance", [0x211448, 0x6533aa, 0xc07ded]) { c in
        c.text("macOS  +  WINDOWS", 34, 30, 17, .heavy, 0xe9bbff)
        c.text(t("Used or remaining?", "Расход или остаток?"), 32, 60, 39)
        for i in 0...1 {
            let x = CGFloat(i) * 280 + 34
            c.box(c.rect(x, 149, 250, 146), 20, color(0x130c31, 0.85))
            c.text(i == 0 ? t("Used", "Потрачено") : t("Left", "Осталось"), x + 23, 167, 22, .medium, 0xe3daff)
            c.text(i == 0 ? "64%" : "36%", x + 22, 198, 45)
            c.box(c.rect(x + 24, 267, 202, 7), 3.5, color(white, 0.18))
            c.box(c.rect(x + 24, 267, i == 0 ? 129 : 73, 7), 3.5, color(i == 0 ? 0xcd9cff : 0x61e8cd))
        }
    }
    try card("\(lang)-alerts", [0x39132c, 0x982e46, 0xff9556]) { c in
        c.text("macOS  +  WINDOWS", 34, 30, 17, .heavy, 0xffc2a7)
        c.text(t("Usage alerts", "Уведомления"), 32, 60, 39)
        c.text(t("Get a warning as you reach your limit.", "Узнайте, когда лимит на исходе."), 34, 119, 25, .medium)
        for i in 0...2 {
            let x = 110 + CGFloat(i * 190)
            let center = NSPoint(x: x, y: 102)
            for track in [true, false] {
                let arc = NSBezierPath()
                let end = track ? 360 : 288 + i * 36
                arc.appendArc(withCenter: center, radius: 58, startAngle: 90, endAngle: CGFloat(90 - end), clockwise: true)
                arc.lineWidth = 11
                arc.lineCapStyle = .round
                (track ? color(white, 0.15) : color([0xffdb94, 0xffac78, 0xff8081][i])).setStroke()
                arc.stroke()
            }
            c.text(["80%", "90%", "100%"][i], x - (i == 2 ? 36 : 32), 221, 29)
        }
    }
}
