import SwiftUI

/// The same mark is used in the toolbar and the Finder icon.
struct AppIcon: View {
    private struct Spark: Shape {
        func path(in rect: CGRect) -> Path {
            let r = rect.width / 2
            let c = rect.midX
            var path = Path()
            path.move(to: CGPoint(x: c, y: 0))
            path.addCurve(to: CGPoint(x: 2*r, y: r), control1: CGPoint(x: 1.15*r, y: 0.72*r), control2: CGPoint(x: 1.28*r, y: 0.85*r))
            path.addCurve(to: CGPoint(x: r, y: 2*r), control1: CGPoint(x: 1.28*r, y: 1.15*r), control2: CGPoint(x: 1.15*r, y: 1.28*r))
            path.addCurve(to: CGPoint(x: 0, y: r), control1: CGPoint(x: 0.85*r, y: 1.28*r), control2: CGPoint(x: 0.72*r, y: 1.15*r))
            path.addCurve(to: CGPoint(x: r, y: 0), control1: CGPoint(x: 0.72*r, y: 0.85*r), control2: CGPoint(x: 0.85*r, y: 0.72*r))
            return path
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let s = proxy.size.width
            let tile = RoundedRectangle(cornerRadius: s * 0.224, style: .continuous)
            ZStack {
                tile.fill(LinearGradient(colors: [
                    Color(red: 0.19, green: 0.22, blue: 0.38),
                    Color(red: 0.075, green: 0.09, blue: 0.17),
                    Color(red: 0.04, green: 0.045, blue: 0.12)
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
                tile.strokeBorder(.white.opacity(0.16), lineWidth: s * 0.006)
                Circle().trim(from: 0, to: 0.75)
                    .stroke(LinearGradient(colors: [
                        Color(red: 0.27, green: 0.51, blue: 1),
                        Color(red: 0.25, green: 1, blue: 0.84)
                    ], startPoint: .topTrailing, endPoint: .bottomLeading),
                    style: StrokeStyle(lineWidth: s * 0.098, lineCap: .round))
                    .frame(width: s * 0.65, height: s * 0.65)
                Circle().trim(from: 0, to: 0.70)
                    .stroke(LinearGradient(colors: [
                        Color(red: 0.52, green: 0.40, blue: 1),
                        Color(red: 0.84, green: 0.69, blue: 1)
                    ], startPoint: .bottomLeading, endPoint: .topTrailing),
                    style: StrokeStyle(lineWidth: s * 0.094, lineCap: .round))
                    .rotationEffect(.degrees(9))
                    .frame(width: s * 0.345, height: s * 0.345)
                Spark().fill(.white)
                    .frame(width: s * 0.31, height: s * 0.31)
                    .offset(x: s * 0.205, y: -s * 0.205)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("AI Usage")
    }
}
