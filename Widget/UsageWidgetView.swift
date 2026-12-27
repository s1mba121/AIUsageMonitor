import SwiftUI
import WidgetKit

struct UsageWidgetView: View {
    private typealias Reading = WidgetSnapshot.Reading
    private typealias Row = WidgetDesign.Row
    let snapshot: WidgetSnapshot
    let date: Date
    let family: WidgetFamily
    var design = WidgetDesign()

    private var compact: Bool { family == .systemSmall }
    private var large: Bool { family == .systemLarge }
    private var language: AppLanguage { AppLanguage(rawValue: snapshot.language) ?? .systemDefault }
    private func text(_ key: String) -> String {
        language.bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    var body: some View {
        let items = design.displayRows(in: snapshot, at: date, capacity: compact ? 3 : (large ? 6 : 5))
        Group {
            if items.isEmpty {
                empty
            } else if large {
                largeView(items)
            } else if design.layout == .automatic && items.count == 1 {
                link(items[0].service) { featured(items[0]) }
            } else if design.layout == .automatic && !compact {
                HStack(spacing: 12) {
                    link(items[0].service) { featured(items[0]).frame(width: 104) }
                    Divider()
                    rows(Array(items.dropFirst()), side: true)
                }
            } else {
                VStack(spacing: 5) {
                    if design.service != .all || (design.remaining && design.inverted.isEmpty) {
                        HStack(spacing: 3) {
                            if design.service != .all { Text(design.service.title).font(.caption.bold()) }
                            Spacer(minLength: 0)
                            if design.remaining && design.inverted.isEmpty {
                                Text(text("widget.left")).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                    rows(items)
                }
            }
        }
        .environment(\.locale, language.locale)
        .monospacedDigit()
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.fill").font(.title2).foregroundStyle(.secondary)
            Text(design.service.title).font(.headline)
            Text(text(design.order.isEmpty ? "widget.empty" : "widget.missing"))
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func link<Content: View>(_ service: WidgetService,
                                    @ViewBuilder content: () -> Content) -> some View {
        Link(destination: design.url(for: service)) {
            content().contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func label(_ item: Reading, short: Bool) -> String {
        let abbreviate = design.labels == .short || (short && design.labels == .automatic)
        if !abbreviate { return item.label }
        if compact && short && design.service != .all && item.gauge.id != "quota" { return item.gauge.title }
        switch item.gauge.id {
        case "primary": return item.provider.title + " · " + text("widget.five")
        case "secondary": return item.provider.title + " · " + text("widget.week")
        default: return item.label
        }
    }

    private func heading(_ item: Reading, short: Bool = false) -> some View {
        HStack(spacing: 4) {
            if design.icons {
                if let icon = item.provider.icon, let url = Bundle.main.url(forResource: icon, withExtension: "svg"),
                   let image = NSImage(contentsOf: url) {
                    Image(nsImage: image).renderingMode(.template).resizable()
                        .frame(width: 14, height: 14).accessibilityHidden(true)
                } else if let symbol = item.provider.symbol {
                    Image(systemName: symbol).accessibilityHidden(true)
                }
            }
            Text(label(item, short: short)).font(.caption.weight(.medium))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    @ViewBuilder private func featured(_ row: Row) -> some View {
        if let item = row.reading {
            featuredReading(item)
        } else {
            VStack(spacing: 8) {
                if design.icons { Image(systemName: "clock").foregroundStyle(.secondary) }
                Text(row.title).font(.caption.bold()).multilineTextAlignment(.center)
                Text(text("unavailable")).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func featuredReading(_ item: Reading) -> some View {
        VStack(spacing: 3) {
            heading(item, short: !compact)
            if design.showsRemaining(item) || !design.inverted.isEmpty {
                Text(text(design.showsRemaining(item) ? "widget.left" : "widget.used"))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 1)
            ring(item, diameter: 64, line: 6)
            Spacer(minLength: 1)
            resetLabel(item.gauge.limit)
        }
        .frame(maxWidth: .infinity)
    }

    private func rows(_ items: [Row], side: Bool = false) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Spacer(minLength: 2) }
                link(row.service) {
                    if let item = row.reading {
                        if compact || side {
                            compactRow(item, dense: items.count >= 3)
                        } else {
                            wideRow(item, spacious: items.count < 4)
                        }
                    } else {
                        HStack(spacing: 4) {
                            Text(row.title).font(.caption.weight(.medium))
                            Spacer(minLength: 0)
                            Text(text("unavailable")).font(.caption2).foregroundStyle(.secondary)
                        }
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func compactRow(_ item: Reading, dense: Bool) -> some View {
        let rings = design.layout == .rings
        let bars = design.layout == .bars || design.layout == .automatic
        let mixed = !design.inverted.isEmpty
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: dense ? 1 : 4) {
                HStack(spacing: 3) {
                    heading(item, short: compact)
                    Spacer(minLength: 0)
                    if !rings { value(item, showMode: !compact) }
                }
                if compact && mixed {
                    HStack(spacing: 3) {
                        mode(item)
                        Spacer(minLength: 0)
                        resetLabel(item.gauge.limit)
                    }
                    if bars { bar(item, height: dense ? 3 : 5) }
                } else if dense {
                    HStack(spacing: 4) {
                        if bars { bar(item, height: 4) }
                        resetLabel(item.gauge.limit).fixedSize()
                    }
                } else {
                    if bars { bar(item, height: 6) }
                    resetLabel(item.gauge.limit)
                }
            }
            if rings { ring(item, diameter: dense ? 28 : 40, line: 3) }
        }
        .accessibilityElement(children: .combine)
    }

    private func wideRow(_ item: Reading, spacious: Bool) -> some View {
        let rings = design.layout == .rings
        let bars = design.layout == .bars || design.layout == .automatic
        return VStack(spacing: 5) {
            HStack(spacing: 7) {
                if rings { ring(item, diameter: spacious ? 32 : 16, line: spacious ? 4 : 2) }
                heading(item).frame(width: 114, alignment: .leading)
                if bars && !spacious { bar(item, height: 5) }
                else { Spacer(minLength: 0) }
                if !rings || !spacious { value(item) }
                else if !design.inverted.isEmpty { mode(item) }
                if design.reset != .hidden {
                    resetLabel(item.gauge.limit).frame(width: 74, alignment: .trailing)
                }
            }
            if bars && spacious { bar(item, height: 6) }
        }
        .accessibilityElement(children: .combine)
    }

    private func largeView(_ items: [Row]) -> some View {
        let providers = design.activity(for: items.compactMap(\.reading))
        let title = design.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title.isEmpty ? design.service.title : title).font(.headline).lineLimit(1)
                Spacer()
                if design.inverted.isEmpty {
                    Text(text(design.remaining ? "widget.left" : "widget.used"))
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
            }
            Divider()
            rows(items)
                .frame(maxHeight: .infinity)
            if design.chart != .hidden {
                Divider()
                Text(text(design.days == .week ? "widget.activity7" : "activity")).font(.subheadline.bold())
                if providers.isEmpty {
                    Text(text("widget.noActivity")).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(providers, id: \.id) { provider in
                    link(WidgetService(rawValue: provider.id) ?? .all) {
                        HStack(spacing: 10) {
                            Text(provider.title).font(.caption.weight(.medium)).frame(width: 50, alignment: .leading)
                            activity(provider, height: items.count <= 3 && providers.count == 1 ? 76 : 24)
                        }
                    }
                }
            }
        }
    }

    private func activity(_ provider: WidgetSnapshot.Provider, height: CGFloat) -> some View {
        let levels = provider.activity ?? []
        let tint = palette(provider.id)
        return Group {
            if design.chart == .line {
                GeometryReader { proxy in
                    Path { path in
                        for (index, level) in levels.enumerated() {
                            let point = CGPoint(x: proxy.size.width * CGFloat(index) / CGFloat(max(1, levels.count - 1)),
                                                y: (height - 3) * (1 - CGFloat(level) / 100) + 1.5)
                            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                        }
                    }
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .widgetAccentable()
                }
            } else {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(levels.indices, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(index == levels.count - 1 ? tint : Color.secondary.opacity(0.48))
                            .frame(height: max(2, height * CGFloat(levels[index]) / 100))
                            .widgetAccentable()
                    }
                }
            }
        }
        .frame(height: height, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(Text(levels.map { "\($0)%" }.joined(separator: ", ")))
    }

    private func palette(_ provider: String) -> Color {
        switch design.palette {
        case .service: return provider == "codex" ? .teal : (provider == "claude" ? .orange : .indigo)
        case .accent: return .accentColor
        case .purple: return .purple
        case .green: return .green
        case .orange: return .orange
        case .mono: return .primary
        case .blue: return .blue
        }
    }

    private func color(_ item: Reading) -> Color {
        let used = item.gauge.limit.percent
        if design.warningAt > 0 && used >= design.warningAt { return used == 100 ? .red : .orange }
        return palette(item.provider.id)
    }

    private func percent(_ item: Reading) -> Int {
        item.gauge.limit.percent(remaining: design.showsRemaining(item))
    }

    private func mode(_ item: Reading) -> some View {
        Text(text(design.showsRemaining(item) ? "widget.leftShort" : "widget.usedShort"))
            .font(.caption2).foregroundStyle(.secondary)
    }

    private func value(_ item: Reading, showMode: Bool = true) -> some View {
        HStack(spacing: 3) {
            if showMode && !design.inverted.isEmpty { mode(item) }
            Text("\(percent(item))%")
                .font(.system(size: design.bold ? 14 : 12, weight: design.bold ? .heavy : .semibold))
                .foregroundStyle(design.layout == .numbers ? color(item) : .primary)
        }
        .fixedSize()
    }

    private func bar(_ item: Reading, height: CGFloat) -> some View {
        GeometryReader { proxy in
            Capsule().fill(.primary.opacity(0.1))
                .overlay(alignment: .leading) {
                    Capsule().fill(color(item))
                        .frame(width: proxy.size.width * CGFloat(percent(item)) / 100)
                        .widgetAccentable()
                }
        }
        .frame(height: height)
    }

    private func ring(_ item: Reading, diameter: CGFloat, line: CGFloat) -> some View {
        ZStack {
            Circle().strokeBorder(.primary.opacity(0.1), lineWidth: line)
            Circle().inset(by: line / 2).trim(from: 0, to: CGFloat(percent(item)) / 100)
                .stroke(color(item), style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            if diameter > 20 {
                Text("\(percent(item))%")
                    .font(.system(size: diameter > 45 ? 18 : 10, weight: design.bold ? .heavy : .semibold, design: .rounded))
                    .minimumScaleFactor(0.65).lineLimit(1).padding(line + 1)
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityLabel(item.label)
        .accessibilityValue(Text("\(percent(item))%"))
    }

    @ViewBuilder private func resetLabel(_ limit: WidgetSnapshot.Limit) -> some View {
        if design.reset != .hidden, let reset = limit.reset {
            HStack(spacing: 3) {
                Image(systemName: "arrow.clockwise").accessibilityLabel(Text(text("widget.reset")))
                if design.reset == .countdown {
                    Text(reset, style: .relative)
                } else {
                    Text(reset.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(language.locale)))
                }
            }
            .font(compact ? .system(size: 9) : .caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1).minimumScaleFactor(0.7)
        }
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
