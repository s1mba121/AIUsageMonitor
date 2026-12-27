import SwiftUI

struct MenuBarLimit {
    let kind: MenuBarLimitKind
    let title: String
    let used: Double?

    static func cursor(_ snapshot: CursorSnapshot?, at now: Date) -> [Self] {
        [.init(kind: .quota, title: snapshot?.limitTitle ?? "Cursor / Grok", used: snapshot?.effectivePercent(now: now))]
    }

    static func codex(_ snapshot: CodexSnapshot?, at now: Date) -> [Self] {
        let limits = snapshot?.rateLimits
        return [
            .init(kind: .fiveHour, title: localized("period.hours5"),
                  used: CodexUsageMath.effectivePercent(limits?.primary, now: now)),
            .init(kind: .week, title: localized("limit.week"),
                  used: CodexUsageMath.effectivePercent(limits?.secondary, now: now))
        ]
    }

    static func claude(_ snapshot: ClaudeSnapshot?, at now: Date) -> [Self] {
        let limits = snapshot?.currentLimits(at: now)
        return [
            .init(kind: .fiveHour, title: localized("period.hours5"),
                  used: ClaudeUsageMath.effectivePercent(limits?.fiveHour, now: now)),
            .init(kind: .week, title: localized("limit.week"),
                  used: ClaudeUsageMath.effectivePercent(limits?.sevenDay, now: now)),
            .init(kind: .spend, title: claudeSpendTitle(limits?.spend?.period),
                  used: ClaudeUsageMath.effectivePercent(limits?.spend, now: now))
        ]
    }
}

struct MenuBarService: Identifiable {
    let descriptor: ProviderDescriptor
    let limits: [MenuBarLimit]
    var id: String { descriptor.id }

    func selected(in options: MenuBarOptions) -> [MenuBarLimit] {
        let selected = limits.filter { options.limits[id]?.contains($0.kind) == true }
        return selected.isEmpty ? limits.filter { $0.kind != .spend } : selected
    }
}

struct MenuBarLayout {
    let services: [MenuBarService]
    let visible: [MenuBarService]
    let options: MenuBarOptions
    let remaining: Bool

    init(services: [MenuBarService], hidden: Set<String>, options: MenuBarOptions, remaining: Bool) {
        var pending = services
        var ordered = [MenuBarService]()
        for id in options.order {
            if let index = pending.firstIndex(where: { $0.id == id }) {
                ordered.append(pending.remove(at: index))
            }
        }
        ordered += pending
        self.services = ordered
        let enabled = ordered.filter { !hidden.contains($0.id) }
        visible = enabled.isEmpty ? Array(ordered.prefix(1)) : enabled
        self.options = options
        self.remaining = remaining
    }

    func moving(_ id: String, to target: String) -> [String]? {
        var order = services.map(\.id)
        guard id != target, let from = order.firstIndex(of: id),
              let to = order.firstIndex(of: target) else { return nil }
        order.insert(order.remove(at: from), at: to)
        return order
    }

    var items: [MenuBarItem] {
        let candidates = visible.map { service in
            MenuBarItem(descriptor: service.descriptor, selected: service.selected(in: options),
                        options: options, remaining: remaining)
        }
        let item: MenuBarItem?
        switch options.mode {
        case .single:
            item = candidates.first { $0.id == options.singleID } ?? candidates.first
        case .critical:
            item = candidates.max { ($0.usage ?? -1) < ($1.usage ?? -1) }
        default:
            return candidates
        }
        return item.map { [$0] } ?? []
    }
}

extension ProviderRegistry {
    func menuBarLayout(settings: AppSettings, now: Date = Date()) -> MenuBarLayout {
        // AppKit inserts new status items on the left. Keep the original left-to-right order.
        let services = providers.reversed().map {
            MenuBarService(descriptor: $0.descriptor, limits: $0.menuBarLimits(at: now))
        }
        return MenuBarLayout(services: services, hidden: settings.hiddenProviderIDs,
                             options: settings.menuBar, remaining: settings.showRemaining)
    }
}

struct MenuBarItem: Identifiable {
    let descriptor: ProviderDescriptor
    let selected: [MenuBarLimit]
    let options: MenuBarOptions
    let remaining: Bool
    var id: String { descriptor.id }

    private var displayed: [MenuBarLimit] {
        let available = selected.filter { $0.used != nil }
        switch options.mode {
        case .compact: return Array(available.prefix(1))
        case .critical: return available.max { ($0.used ?? -1) < ($1.used ?? -1) }.map { [$0] } ?? []
        default: return available
        }
    }

    var usage: Double? { displayed.compactMap(\.used).max() }

    var text: String {
        if options.mode == .icons { return "" }
        let limits = displayed
        guard !limits.isEmpty else { return "—" }
        return limits.compactMap { limit -> String? in
            guard let value = menuBarPercent(limit.used, remaining: remaining) else { return nil }
            let short = Format.percentShort(value)
            switch limit.kind {
            case .quota: return options.mode == .compact ? short : Format.percent(value)
            case .week where limits.first?.kind == .week: return localized("menu.week", short)
            case .spend: return "$" + short
            default: return short
            }
        }.joined(separator: " · ")
    }

    var help: String {
        let details = selected.map { limit in
            let value = menuBarPercent(limit.used, remaining: remaining).map(Format.percent) ?? "—"
            return localized(remaining ? "menu.remaining" : "menu.usage", limit.title, value)
        }
        return ([descriptor.title] + details).joined(separator: "\n")
    }

    var tint: NSColor? {
        guard options.colors, let usage, usage >= 80 else { return nil }
        return usage >= 90 ? .systemRed : .systemOrange
    }

    @MainActor var image: NSImage? {
        let mark = ProviderIcons.menuNSImage(for: descriptor)
        guard let icon = mark, options.rings, let usage else { return mark }
        let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { rect in
            icon.draw(in: rect.insetBy(dx: 4, dy: 4))
            let track = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
            track.lineWidth = 1.6
            NSColor.black.withAlphaComponent(0.25).setStroke()
            track.stroke()
            if usage > 0 {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: NSPoint(x: rect.midX, y: rect.midY), radius: 9,
                              startAngle: 90, endAngle: 90 - min(usage, 100) * 3.6, clockwise: true)
                arc.lineWidth = track.lineWidth
                arc.lineCapStyle = .round
                NSColor.black.setStroke()
                arc.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

struct MenuBarPreview: View {
    let items: [MenuBarItem]

    var body: some View {
        HStack(spacing: 16) {
            ForEach(items) { item in
                HStack(spacing: 5) {
                    if let image = item.image { Image(nsImage: image).renderingMode(.template) }
                    if !item.text.isEmpty { Text(item.text).monospacedDigit() }
                }
                .foregroundStyle(item.tint.map(Color.init(nsColor:)) ?? .primary)
                .help(item.help)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.help)
            }
        }
    }
}
