import Foundation
import SwiftUI

@MainActor
extension CodexUsageStore: UsageProvider {
    var descriptor: ProviderDescriptor {
        ProviderDescriptor(
            id: "codex",
            title: "Codex",
            dashboard: URL(string: "https://chatgpt.com/settings/usage")!,
            dashboardTitle: localized("menu.codex"),
            iconName: "codex",
            systemSymbol: "chevron.left.forwardslash.chevron.right",
            appName: "Codex",
            colorIconName: "codex-color"
        )
    }

    var account: (plan: String, email: String)? { snapshot.map { ($0.planName, $0.email) } }
    var hasContent: Bool { snapshot != nil }
    var updatedAt: Date? { snapshot?.updatedAt }
    var errorIcon: String { "exclamationmark.triangle" }
    var errorTitle: String { localized("codex.loadError") }
    var loadingTitle: String { localized("codex.loading") }
    var loadingHint: String { localized("codex.loadingHint") }
    var refreshHelp: String { localized("refresh.codex") }
    var statusNote: String? {
        guard snapshot?.limitsAreLive == false else { return nil }
        return localized("refresh.local")
    }

    var alertLimits: [UsageLimit] {
        guard let snapshot else { return [] }
        let limits = snapshot.rateLimits
        return [("primary", "period.hours5", limits?.primary), ("secondary", "limit.week", limits?.secondary)]
            .compactMap { source, title, window in
                guard let window else { return nil }
                return UsageLimit(source: "codex." + source, account: snapshot.email,
                                  title: "Codex · " + localized(title),
                                  used: window.usedPercent, reset: window.resetsAt,
                                  observedAt: snapshot.limitsObservedAt, weekly: window.windowMinutes == 7 * 24 * 60)
            }
    }

    func makeContent() -> AnyView {
        guard let snapshot else { return AnyView(EmptyView()) }
        return AnyView(CodexUsagePanel(snapshot: snapshot, preferences: preferences))
    }

    func menuBarLimits(at now: Date) -> [MenuBarLimit] {
        MenuBarLimit.codex(snapshot, at: now)
    }

    func widgetContribution() -> WidgetSnapshot.Provider? {
        guard let snapshot else { return nil }
        let observed = snapshot.limitsObservedAt ?? snapshot.updatedAt
        var gauges: [WidgetSnapshot.Gauge] = []
        func append(_ id: String, _ title: String, _ window: CodexRateWindow?) {
            guard let window, let limit = WidgetSnapshot.Limit(window.usedPercent,
                                                                reset: window.resetsAt, observed: observed) else { return }
            gauges.append(.init(id: id, title: title, limit: limit))
        }
        append("primary", localized("period.hours5"), snapshot.rateLimits?.primary)
        append("secondary", localized("limit.week"), snapshot.rateLimits?.secondary)
        guard !gauges.isEmpty else { return nil }
        return WidgetSnapshot.Provider(
            id: descriptor.id,
            title: descriptor.title,
            icon: descriptor.iconName,
            symbol: descriptor.systemSymbol,
            gauges: gauges
        )
    }
}
