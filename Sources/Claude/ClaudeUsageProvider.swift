import Foundation
import SwiftUI

@MainActor
extension ClaudeUsageStore: UsageProvider {
    var descriptor: ProviderDescriptor {
        ProviderDescriptor(
            id: "claude",
            title: "Claude",
            dashboard: URL(string: "https://claude.ai/settings/usage")!,
            dashboardTitle: localized("menu.claude"),
            iconName: "claude",
            systemSymbol: "sparkles",
            appName: nil,
            colorIconName: "claude-color"
        )
    }

    var hasContent: Bool { snapshot != nil }
    var updatedAt: Date? { snapshot?.updatedAt }
    var errorIcon: String { "exclamationmark.triangle" }
    var errorTitle: String { localized("claude.loadError") }
    var loadingTitle: String { localized("claude.loading") }
    var loadingHint: String { localized("claude.loadingHint") }
    var refreshHelp: String { localized("refresh.claude") }
    var statusNote: String? { localized("refresh.local") }

    var alertLimits: [UsageLimit] {
        guard let snapshot else { return [] }
        var limits: [UsageLimit] = []
        if let window = snapshot.rateLimits?.fiveHour {
            limits.append(UsageLimit(
                source: "claude.primary",
                account: snapshot.email,
                title: "Claude Code · " + localized("period.hours5"),
                used: window.usedPercent,
                reset: window.resetsAt, observedAt: snapshot.ratesObservedAt
            ))
        }
        if let window = snapshot.rateLimits?.sevenDay {
            limits.append(UsageLimit(
                source: "claude.secondary",
                account: snapshot.email,
                title: "Claude Code · " + localized("limit.week"),
                used: window.usedPercent,
                reset: window.resetsAt, observedAt: snapshot.ratesObservedAt, weekly: true
            ))
        }
        if let spend = snapshot.rateLimits?.spend {
            limits.append(UsageLimit(
                source: "claude.spend",
                account: snapshot.email,
                title: "Claude Code · " + claudeSpendTitle(spend.period),
                used: spend.usedPercent,
                reset: spend.resetsAt, observedAt: snapshot.ratesObservedAt, weekly: spend.period?.lowercased() == "weekly"
            ))
        }
        return limits
    }

    func makeContent() -> AnyView {
        guard let snapshot else { return AnyView(EmptyView()) }
        return AnyView(ClaudeUsagePanel(snapshot: snapshot, preferences: preferences, statusline: statusline))
    }

    func menuBarLimits(at now: Date) -> [MenuBarLimit] {
        MenuBarLimit.claude(snapshot, at: now)
    }

    func widgetContribution() -> WidgetSnapshot.Provider? {
        guard let snapshot else { return nil }
        let now = Date()
        var gauges: [WidgetSnapshot.Gauge] = []
        func append(_ id: String, _ title: String, _ window: ClaudeRateWindow?) {
            guard let window,
                  let used = ClaudeUsageMath.effectivePercent(window, now: now),
                  let limit = WidgetSnapshot.Limit(used, reset: window.resetsAt, observed: snapshot.updatedAt) else {
                return
            }
            gauges.append(.init(id: id, title: title, limit: limit))
        }
        append("primary", localized("period.hours5"), snapshot.rateLimits?.fiveHour)
        append("secondary", localized("limit.week"), snapshot.rateLimits?.sevenDay)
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