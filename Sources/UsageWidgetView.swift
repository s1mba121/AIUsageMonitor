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

    var body: some View {
        let providers = snapshot.currentProviders(at: date)
        Group {
            if providers.isEmpty {
                empty
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(providers.enumerated()), id: \.element.id) { index, provider in
                        if index > 0 { Spacer(minLength: compact ? 6 : 4) }
                        if compact { compactRow(provider) } else { regularRow(provider) }
                    }
                }
                .frame(maxHeight: .infinity, alignment: providers.count > 1 ? .center : .top)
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

    // One row per provider, so no limit is ever hidden behind "+N".
    private func compactRow(_ provider: WidgetSnapshot.Provider) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                heading(provider.title, provider: provider)
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    ForEach(provider.gauges, id: \.id) { gauge in
                        percent(gauge.limit)
                            .foregroundStyle(gauge.limit.percent >= 80 ? color(gauge.limit) : .primary)
                    }
                }
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
            }
            HStack(spacing: 4) {
                ForEach(provider.gauges, id: \.id) { bar($0.limit) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([provider.title] + provider.gauges.map { "\($0.title) \($0.limit.percent)%" })
            .joined(separator: ", "))
    }

    private func regularRow(_ provider: WidgetSnapshot.Provider) -> some View {
        HStack(spacing: 10) {
            heading(provider.title, provider: provider)
                .frame(width: 68, alignment: .leading)
            ForEach(provider.gauges, id: \.id) { gauge in
                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        Text(gauge.title).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                        percent(gauge.limit).font(.caption.weight(.semibold)).fixedSize()
                    }
                    bar(gauge.limit)
                    resetLabel(gauge.limit).frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func bar(_ limit: WidgetSnapshot.Limit) -> some View {
        GeometryReader { proxy in
            Capsule().fill(.primary.opacity(0.1))
                .overlay(alignment: .leading) {
                    Capsule().fill(color(limit))
                        .frame(width: proxy.size.width * CGFloat(limit.percent) / 100)
                        .widgetAccentable()
                }
        }
        .frame(height: 4)
    }

    private func heading(_ title: String, provider: WidgetSnapshot.Provider) -> some View {
        HStack(spacing: 4) {
            if let icon = provider.icon,
               let url = Bundle.main.url(forResource: icon, withExtension: "svg"),
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image).renderingMode(.template).resizable()
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
            } else if let symbol = provider.symbol {
                Image(systemName: symbol)
                    .font(.system(size: 12))
                    .accessibilityHidden(true)
            }
            Text(title).font(.caption.weight(.medium))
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