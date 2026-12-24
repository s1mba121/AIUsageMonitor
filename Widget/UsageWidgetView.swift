import SwiftUI
import WidgetKit

struct UsageWidgetView: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let compact: Bool

    private struct DisplayGauge: Identifiable {
        let provider: WidgetSnapshot.Provider
        let gauge: WidgetSnapshot.Gauge
        let providerGaugeCount: Int

        var id: String { provider.id + "/" + gauge.id }
        var label: String {
            providerGaugeCount == 1 ? provider.title : "\(provider.title) · \(gauge.title)"
        }
    }

    private var language: AppLanguage {
        AppLanguage(rawValue: snapshot.language) ?? .systemDefault
    }

    private func text(_ key: String) -> String {
        language.bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    private var gauges: [DisplayGauge] {
        snapshot.currentProviders(at: date).flatMap { provider in
            provider.gauges.map {
                DisplayGauge(provider: provider, gauge: $0, providerGaugeCount: provider.gauges.count)
            }
        }
    }

    var body: some View {
        let items = gauges
        Group {
            if items.isEmpty {
                empty
            } else if compact {
                compactView(items)
            } else {
                regularView(items)
            }
        }
        .environment(\.locale, language.locale)
        .monospacedDigit()
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.fill").font(.title2).foregroundStyle(.secondary)
            Text("AI Usage").font(.headline)
            Text(text("widget.empty")).font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func compactView(_ items: [DisplayGauge]) -> some View {
        let visible = Array(items.prefix(3))
        return VStack(spacing: 0) {
            ForEach(Array(visible.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Spacer(minLength: 4) }
                row(item.label, provider: item.provider, limit: item.gauge.limit)
            }
            if items.count > visible.count {
                Text("+\(items.count - visible.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func regularView(_ items: [DisplayGauge]) -> some View {
        let first = items[0]
        let rest = Array(items.dropFirst().prefix(4))
        if rest.isEmpty {
            VStack(spacing: 5) {
                heading(first.label, provider: first.provider)
                ring(first.gauge.limit, label: first.label)
                resetLabel(first.gauge.limit)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(spacing: 16) {
                VStack(spacing: 0) {
                    heading(first.label, provider: first.provider)
                    Spacer(minLength: 5)
                    ring(first.gauge.limit, label: first.label)
                    Spacer(minLength: 5)
                    resetLabel(first.gauge.limit)
                }
                .frame(width: 100)
                Divider()
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rest.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Spacer(minLength: 6) }
                        row(item.label, provider: item.provider, limit: item.gauge.limit)
                    }
                    if items.count > rest.count + 1 {
                        Text("+\(items.count - rest.count - 1)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func heading(_ title: String, provider: WidgetSnapshot.Provider) -> some View {
        HStack(spacing: 5) {
            if let icon = provider.icon,
               let url = Bundle.main.url(forResource: icon, withExtension: "svg"),
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image).renderingMode(.template).resizable()
                    .frame(width: compact ? 14 : 16, height: compact ? 14 : 16)
                    .accessibilityHidden(true)
            } else if let symbol = provider.symbol {
                Image(systemName: symbol)
                    .font(.system(size: compact ? 12 : 14))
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

    private func ring(_ limit: WidgetSnapshot.Limit, label: String) -> some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.1), lineWidth: 6)
            Circle().trim(from: 0, to: CGFloat(limit.percent) / 100)
                .stroke(color(limit), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            percent(limit).font(.system(size: 18, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.7).padding(5)
        }
        .frame(maxWidth: 68, maxHeight: 68)
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel(label)
        .accessibilityValue(percent(limit))
    }

    private func row(_ title: String, provider: WidgetSnapshot.Provider, limit: WidgetSnapshot.Limit) -> some View {
        VStack(spacing: compact ? 5 : 4) {
            HStack(spacing: 4) {
                if compact {
                    heading(title, provider: provider)
                } else {
                    Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                percent(limit).font(.callout.weight(.semibold)).fixedSize()
            }
            GeometryReader { proxy in
                Capsule().fill(.primary.opacity(0.1))
                    .overlay(alignment: .leading) {
                        Capsule().fill(color(limit))
                            .frame(width: proxy.size.width * CGFloat(limit.percent) / 100)
                            .widgetAccentable()
                    }
            }
            .frame(height: 5)
            if !compact { resetLabel(limit).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func resetLabel(_ limit: WidgetSnapshot.Limit) -> some View {
        HStack(spacing: 3) {
            if let reset = limit.reset {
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
