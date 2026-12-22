import SwiftUI
import WidgetKit

struct UsageWidgetView: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let compact: Bool

    private var language: AppLanguage {
        AppLanguage(rawValue: snapshot.language) ?? .systemDefault
    }

    private func text(_ key: String) -> String {
        language.bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    private func current(_ value: WidgetSnapshot.Limit?) -> WidgetSnapshot.Limit? {
        value?.isCurrent(at: date) == true ? value : nil
    }

    private var cursor: WidgetSnapshot.Limit? { current(snapshot.cursor) }
    private var primary: WidgetSnapshot.Limit? { current(snapshot.fiveHours) }
    private var weekly: WidgetSnapshot.Limit? { current(snapshot.week) }

    var body: some View {
        Group {
            if cursor == nil && primary == nil && weekly == nil {
                VStack(spacing: 8) {
                    Image(systemName: "chart.bar.fill").font(.title2).foregroundStyle(.secondary)
                    Text("AI Usage").font(.headline)
                    Text(text("widget.empty")).font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if compact {
                VStack(spacing: 0) {
                    row("Cursor", icon: "cursor", value: cursor)
                    Spacer(minLength: 4)
                    row("Codex " + text("widget.five"), icon: "codex", value: primary)
                    Spacer(minLength: 4)
                    row("Codex " + text("widget.week"), icon: "codex", value: weekly)
                }
            } else {
                HStack(spacing: 16) {
                    VStack(spacing: 0) {
                        heading("Cursor", icon: "cursor")
                        Spacer(minLength: 5)
                        ring
                        Spacer(minLength: 5)
                        resetLabel(cursor)
                    }
                    .frame(width: 100)
                    Divider()
                    VStack(alignment: .leading, spacing: 0) {
                        heading("Codex", icon: "codex")
                        Spacer(minLength: 6)
                        row(text("period.hours5"), value: primary)
                        Spacer(minLength: 6)
                        row(text("limit.week"), value: weekly)
                    }
                }
            }
        }
        .environment(\.locale, language.locale)
        .monospacedDigit()
    }

    private func heading(_ title: String, icon: String) -> some View {
        HStack(spacing: 5) {
            if let url = Bundle.main.url(forResource: icon, withExtension: "svg"),
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image).renderingMode(.template).resizable()
                    .frame(width: compact ? 14 : 16, height: compact ? 14 : 16)
                    .accessibilityHidden(true)
            }
            Text(title).font(compact ? .caption.weight(.medium) : .headline)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func color(_ value: WidgetSnapshot.Limit?) -> Color {
        switch value?.percent ?? 0 {
        case 100...: return .red
        case 80...: return .orange
        default: return .blue
        }
    }

    private func percent(_ value: WidgetSnapshot.Limit?) -> Text {
        Text(value.map { "\($0.percent)%" } ?? "—")
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.1), lineWidth: 6)
            Circle().trim(from: 0, to: CGFloat(cursor?.percent ?? 0) / 100)
                .stroke(color(cursor), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            percent(cursor).font(.system(size: 18, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.7).padding(5)
        }
        .frame(maxWidth: 68, maxHeight: 68)
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Cursor")
        .accessibilityValue(percent(cursor))
    }

    private func row(_ title: String, icon: String? = nil, value: WidgetSnapshot.Limit?) -> some View {
        VStack(spacing: compact ? 5 : 4) {
            HStack(spacing: 4) {
                if let icon {
                    heading(title, icon: icon)
                } else {
                    Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                percent(value).font(.callout.weight(.semibold)).fixedSize()
            }
            GeometryReader { proxy in
                Capsule().fill(.primary.opacity(0.1))
                    .overlay(alignment: .leading) {
                        Capsule().fill(color(value))
                            .frame(width: proxy.size.width * CGFloat(value?.percent ?? 0) / 100)
                            .widgetAccentable()
                    }
            }
            .frame(height: 5)
            if !compact { resetLabel(value).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func resetLabel(_ value: WidgetSnapshot.Limit?) -> some View {
        HStack(spacing: 3) {
            if let reset = value?.reset {
                Image(systemName: "arrow.clockwise").accessibilityLabel(Text(text("widget.reset")))
                Text(reset.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(language.locale)))
            } else {
                Text("—")
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}
