import SwiftUI

struct AppIcon: View {
    var body: some View {
        GeometryReader { proxy in
            let side = proxy.size.width
            let tile = RoundedRectangle(cornerRadius: side * 0.225, style: .continuous)
            ZStack {
                tile.fill(LinearGradient(
                    colors: [Color(white: 0.19), Color(white: 0.055)],
                    startPoint: .top, endPoint: .bottom
                ))
                tile.strokeBorder(.black.opacity(0.13), lineWidth: side * 0.006)
                tile.strokeBorder(.white.opacity(0.19), lineWidth: side * 0.006).padding(side * 0.006)
                Canvas { context, size in
                    context.scaleBy(x: size.width / 100, y: size.width / 100)
                    let orange = Color(red: 1, green: 0.39, blue: 0.10)
                    var u = Path()
                    u.move(to: .init(x: 29, y: 21))
                    u.addLine(to: .init(x: 29, y: 53))
                    u.addArc(center: .init(x: 50, y: 53), radius: 21, startAngle: .degrees(180), endAngle: .zero, clockwise: true)
                    u.addLine(to: .init(x: 71, y: 42))
                    context.stroke(u, with: .color(.white), lineWidth: 15)
                    context.fill(Path(CGRect(x: 63.5, y: 21, width: 15, height: 15)), with: .color(orange))
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
