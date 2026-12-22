import SwiftUI

/// A mechanical meter. The face is drawn in a 100 × 100 coordinate system.
struct AppIcon: View {
    private let ink = Color(white: 0.13)
    private let vermilion = Color(red: 0.90, green: 0.23, blue: 0.10)

    var body: some View {
        GeometryReader { proxy in
            let side = proxy.size.width
            let shell = RoundedRectangle(cornerRadius: side * 0.225, style: .continuous)
            let rim = RoundedRectangle(cornerRadius: side * 0.17, style: .continuous)
            ZStack {
                shell.fill(LinearGradient(colors: [Color(white: 0.39), Color(white: 0.16), Color(white: 0.10)],
                                          startPoint: .top, endPoint: .bottom))
                shell.strokeBorder(.black.opacity(0.42), lineWidth: side * 0.009)
                shell.strokeBorder(.white.opacity(0.28), lineWidth: side * 0.007)
                    .padding(side * 0.009)
                rim.fill(LinearGradient(colors: [Color(white: 0.055), Color(white: 0.42)],
                                        startPoint: .top, endPoint: .bottom))
                    .padding(side * 0.065)
                rim.fill(LinearGradient(colors: [
                    Color(red: 0.83, green: 0.82, blue: 0.76),
                    Color(red: 1.00, green: 0.99, blue: 0.94),
                    Color(red: 0.94, green: 0.93, blue: 0.88)
                ], startPoint: .top, endPoint: .bottom))
                .padding(side * 0.088)
                Canvas { context, size in
                    context.scaleBy(x: size.width / 100, y: size.width / 100)
                    drawDial(in: &context, small: side < 48)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func drawDial(in context: inout GraphicsContext, small: Bool) {
        let pivot = CGPoint(x: 50, y: 71)
        func point(_ angle: Double, _ radius: CGFloat) -> CGPoint {
            let a = angle * Double.pi / 180
            return CGPoint(x: pivot.x + sin(a) * radius, y: pivot.y - cos(a) * radius)
        }
        for tick in stride(from: -8, through: 8, by: small ? 4 : 1) {
            let major = tick.isMultiple(of: 4)
            let angle = Double(tick) * 5
            var mark = Path()
            mark.move(to: point(angle, major ? 38 : 43))
            mark.addLine(to: point(angle, 49))
            context.stroke(mark, with: .color(tick >= 5 ? vermilion : ink),
                           lineWidth: small ? 5 : (major ? 3.2 : 1.3))
        }
        if !small {
            var limit = Path()
            limit.addArc(center: pivot, radius: 52, startAngle: .degrees(-65), endAngle: .degrees(-49), clockwise: false)
            context.stroke(limit, with: .color(vermilion), lineWidth: 3)
        }
        let angle = 18.0
        var needle = Path()
        let width: CGFloat = small ? 4 : 2.7
        needle.move(to: point(angle - 90, width))
        needle.addLine(to: point(angle - 1.5, 47))
        needle.addLine(to: point(angle + 1.5, 47))
        needle.addLine(to: point(angle + 90, width))
        needle.closeSubpath()
        if !small {
            context.fill(needle.applying(.init(translationX: 1, y: 2)), with: .color(.black.opacity(0.12)))
        }
        context.fill(needle, with: .color(vermilion))
        context.fill(Path(ellipseIn: CGRect(x: 41, y: 62, width: 18, height: 18)), with: .color(ink))
        if !small {
            context.fill(Path(ellipseIn: CGRect(x: 46, y: 67, width: 8, height: 8)),
                         with: .linearGradient(Gradient(colors: [Color(white: 0.85), Color(white: 0.38)]),
                                               startPoint: CGPoint(x: 50, y: 67), endPoint: CGPoint(x: 50, y: 75)))
        }
    }
}
