import SwiftUI

struct LimitCard<Details: View>: View {
    let source: SourceTab
    let plan: String
    let email: String
    let title: String
    let percent: Double?
    let reset: Date?
    let now: Date
    var blocked = false
    var missingHint = "Обновите данные или проверьте лимиты в личном кабинете."
    @ViewBuilder var details: () -> Details

    private var expired: Bool { reset.map { $0 <= now } ?? false }
    private var used: Double? { expired ? nil : percent }
    private var exhausted: Bool { blocked || (used ?? 0) >= 100 }

    private var tint: Color {
        source.limitColor(exhausted ? 100 : used ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(plan)
                    .fontWeight(.semibold)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                Text(email)
                    .foregroundStyle(.white.opacity(0.75))
                    .truncationMode(.middle)
                    .help(email)
            }
            .font(.system(size: 12))
            .lineLimit(1)
            HStack(spacing: 22) {
                gauge
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                    if let used {
                        Text(exhausted ? "Лимит исчерпан" : "Осталось " + Format.percent(max(0, 100 - used)))
                            .foregroundStyle(tint)
                            .fontWeight(.semibold)
                        if let reset {
                            Text(Format.resetLabel(reset, now: now))
                                .padding(.top, 4)
                            Text(Format.resetFormatter.string(from: reset))
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.74))
                        } else {
                            Text("Дата сброса неизвестна")
                                .foregroundStyle(.white.opacity(0.74))
                        }
                    } else {
                        Text(expired ? "Период завершён" : "Нет данных о лимите")
                            .foregroundStyle(tint)
                        Text(expired ? "Ожидаем новые данные" : missingHint)
                            .foregroundStyle(.white.opacity(0.78))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.system(size: 13))
            }
            .accessibilityElement(children: .combine)
            details()
        }
        .monospacedDigit()
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background {
            let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
            shape.fill(Color(red: 0.085, green: 0.10, blue: 0.17))
            shape.fill(RadialGradient(colors: [source.accent.opacity(0.30), .clear],
                                      center: .topLeading, startRadius: 0, endRadius: 320))
            shape.strokeBorder(.white.opacity(0.11))
        }
    }

    private var gauge: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.13), lineWidth: 8)
            if let used, used > 0 {
                Circle()
                    .trim(from: 0, to: min(used / 100, 1))
                    .stroke(AngularGradient(colors: [tint.opacity(0.62), tint], center: .center, startAngle: .zero,
                                            endAngle: .degrees(360 * min(used / 100, 1))),
                            style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 2) {
                Text(used.map { $0 == 100 ? "100%" : Format.percent($0) } ?? "—")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if used != nil {
                    Text("занято").font(.system(size: 11)).foregroundStyle(.white.opacity(0.8))
                }
            }
            .frame(width: 80)
        }
        .frame(width: 90, height: 90)
        .padding(4)
    }
}

extension SourceTab {
    func limitColor(_ value: Double) -> Color {
        if value >= 90 { return Color(red: 1, green: 0.49, blue: 0.47) }
        if value >= 70 { return Color(red: 1, green: 0.78, blue: 0.36) }
        return highlight
    }
}
