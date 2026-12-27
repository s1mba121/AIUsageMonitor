import SwiftUI
import WidgetKit

struct UsageWidgetView: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let family: WidgetFamily
    var service: WidgetService = .all
    var remaining = false
    var preferred: String? = nil
    private var compact: Bool { family == .systemSmall }

    private var language: AppLanguage {
        AppLanguage(rawValue: snapshot.language) ?? .systemDefault
    }

    private func text(_ key: String) -> String {
        language.bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    var body: some View {
        let capacity = compact ? 3 : (family == .systemMedium ? 5 : Int.max)
        let items = snapshot.visibleReadings(at: date, service: service, preferred: preferred, capacity: capacity)
        Group {
            if items.isEmpty {
                empty
            } else if family == .systemLarge {
                largeView(items)
            } else if items.count == 1 {
                link(items[0].provider) { featured(items[0]) }
            } else if compact {
                VStack(spacing: 0) {
                    if service != .all || remaining {
                        HStack(spacing: 4) {
                            if service != .all { Text(service.title).font(.caption.bold()) }
                            Spacer(minLength: 0)
                            if remaining { Text(text("widget.left")).font(.caption2).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 2)
                    }
                    rows(items)
                }
            } else {
                HStack(spacing: 12) {
                    link(items[0].provider) { featured(items[0]).frame(width: 104) }
                    Divider()
                    VStack(spacing: 0) { rows(Array(items.dropFirst())) }
                }
            }
        }
        .environment(\.locale, language.locale)
        .monospacedDigit()
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.fill").font(.title2).foregroundStyle(.secondary)
            Text(service.title).font(.headline)
            Text(text("widget.empty")).font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func link<Content: View>(_ provider: WidgetSnapshot.Provider,
                                                  @ViewBuilder content: () -> Content) -> some View {
        if let service = WidgetService(rawValue: provider.id) {
            Link(destination: service.url) { content().contentShape(Rectangle()) }
                .buttonStyle(.plain)
        } else {
            content()
        }
    }

    private func shortLabel(_ item: WidgetSnapshot.Reading) -> String {
        if compact && service != .all && item.gauge.id != "quota" { return item.gauge.title }
        switch item.gauge.id {
        case "primary": return item.provider.title + " · " + text("widget.five")
        case "secondary": return item.provider.title + " · " + text("widget.week")
        default: return item.label
        }
    }

    private func featured(_ item: WidgetSnapshot.Reading) -> some View {
        VStack(spacing: 3) {
            heading(shortLabel(item), provider: item.provider)
            if remaining { Text(text("widget.left")).font(.caption2).foregroundStyle(.secondary) }
            Spacer(minLength: 1)
            ring(item.gauge.limit, label: item.label)
            Spacer(minLength: 1)
            resetLabel(item.gauge.limit)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func rows(_ items: [WidgetSnapshot.Reading]) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            if index > 0 { Spacer(minLength: 2) }
            link(item.provider) {
                row(compact ? shortLabel(item) : item.label, provider: item.provider, limit: item.gauge.limit,
                    dense: !compact && items.count >= 3)
            }
        }
    }

    private func largeView(_ items: [WidgetSnapshot.Reading]) -> some View {
        let providers = snapshot.currentProviders(at: date).filter {
            (service == .all || $0.id == service.rawValue) && $0.activity?.isEmpty == false
        }
        let spacious = items.count <= 3
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(service.title).font(.headline)
                Spacer()
                Text(text(remaining ? "widget.left" : "widget.used"))
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            Divider()
            ForEach(items) { item in
                link(item.provider) {
                    if spacious {
                        VStack(spacing: 7) {
                            HStack {
                                heading(item.label, provider: item.provider)
                                Spacer()
                                resetLabel(item.gauge.limit)
                                percent(item.gauge.limit).font(.headline).frame(width: 44, alignment: .trailing)
                            }
                            bar(item.gauge.limit, height: 7)
                        }
                        .frame(maxHeight: 65)
                    } else {
                        HStack(spacing: 8) {
                            heading(item.label, provider: item.provider)
                                .frame(width: 122, alignment: .leading)
                            bar(item.gauge.limit, height: 6)
                            percent(item.gauge.limit).font(.callout.bold())
                                .frame(width: 39, alignment: .trailing)
                            resetLabel(item.gauge.limit)
                                .frame(width: 74, alignment: .trailing)
                        }
                        .frame(maxHeight: 34)
                    }
                }
            }
            Spacer(minLength: 0)
            Divider()
            Text(text("activity")).font(.subheadline.bold())
            if providers.isEmpty {
                Text(text("widget.noActivity")).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(providers, id: \.id) { provider in
                link(provider) {
                    HStack(spacing: 10) {
                        Text(provider.title).font(.caption.weight(.medium)).frame(width: 50, alignment: .leading)
                        activity(provider.activity ?? [], height: spacious && providers.count == 1 ? 76 : 24)
                    }
                }
            }
        }
    }

    private func activity(_ levels: [Int], height: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(levels.indices, id: \.self) { index in
                let latest = index == levels.count - 1
                RoundedRectangle(cornerRadius: 2)
                    .fill(latest ? Color.accentColor : Color.secondary.opacity(0.48))
                    .frame(height: max(2, height * CGFloat(levels[index]) / 100))
                    .widgetAccentable()
            }
        }
        .frame(height: height, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(text("activity")))
        .accessibilityValue(Text(levels.map { "\($0)%" }.joined(separator: ", ")))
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
            Text(title).font(compact || family == .systemLarge ? .caption.weight(.medium) : .headline)
        }
        .lineLimit(1)
        .minimumScaleFactor(compact ? 0.65 : 0.8)
    }

    private func color(_ value: WidgetSnapshot.Limit) -> Color {
        switch value.percent {
        case 100...: return .red
        case 80...: return .orange
        default: return .blue
        }
    }

    private func percent(_ value: WidgetSnapshot.Limit) -> Text {
        Text("\(value.percent(remaining: remaining))%")
    }

    private func bar(_ limit: WidgetSnapshot.Limit, height: CGFloat) -> some View {
        GeometryReader { proxy in
            Capsule().fill(.primary.opacity(0.1))
                .overlay(alignment: .leading) {
                    Capsule().fill(color(limit))
                        .frame(width: proxy.size.width * CGFloat(limit.percent(remaining: remaining)) / 100)
                        .widgetAccentable()
                }
        }
        .frame(height: height)
    }

    private func ring(_ limit: WidgetSnapshot.Limit, label: String) -> some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.1), lineWidth: 6)
            Circle().trim(from: 0, to: CGFloat(limit.percent(remaining: remaining)) / 100)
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

    private func row(_ title: String, provider: WidgetSnapshot.Provider, limit: WidgetSnapshot.Limit,
                     dense: Bool = false) -> some View {
        VStack(spacing: dense ? 1 : (compact ? 5 : 4)) {
            HStack(spacing: 4) {
                if compact {
                    heading(title, provider: provider)
                } else {
                    Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                percent(limit).font(.callout.weight(.semibold)).fixedSize()
            }
            HStack(spacing: 6) {
                bar(limit, height: dense ? 4 : 5)
                if dense { resetLabel(limit).fixedSize() }
            }
            if !compact && !dense { resetLabel(limit).frame(maxWidth: .infinity, alignment: .leading) }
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

extension WidgetSnapshot {
    static func example(language: AppLanguage, now: Date) -> Self {
        func gauge(_ id: String, _ key: String, _ percent: Double, _ delay: TimeInterval) -> Gauge {
            let title = language.bundle.localizedString(forKey: key, value: nil, table: nil)
            return Gauge(id: id, title: title, limit: Limit(percent, reset: now.addingTimeInterval(delay), observed: now)!)
        }
        return Self(language: language.rawValue, providers: [
            .init(id: "cursor", title: "Cursor", icon: "cursor", symbol: "cursorarrow.rays",
                  gauges: [gauge("quota", "widget.quota", 42, 90000)]),
            .init(id: "codex", title: "Codex", icon: "codex", symbol: "terminal",
                  gauges: [gauge("primary", "period.hours5", 83, 4800), gauge("secondary", "limit.week", 36, 340000)],
                  activity: [18, 30, 0, 20, 35, 85, 22, 42, 61, 48, 77, 100, 31, 72]),
            .init(id: "claude", title: "Claude", icon: "claude", symbol: "sparkle",
                  gauges: [gauge("primary", "period.hours5", 57, 9800), gauge("secondary", "limit.week", 24, 164000),
                           gauge("spend", "menuBar.spend", 18, 650000)],
                  activity: [23, 12, 0, 0, 25, 30, 68, 32, 90, 43, 100, 70, 50, 37])
        ])
    }
}
