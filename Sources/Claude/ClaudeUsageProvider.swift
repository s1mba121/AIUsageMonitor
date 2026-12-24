import Foundation
import SwiftUI

@MainActor
extension ClaudeUsageStore: UsageProvider {
    var descriptor: ProviderDescriptor {
        ProviderDescriptor(
            id: "claude",
            title: "Claude Code",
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
                reset: window.resetsAt
            ))
        }
        if let window = snapshot.rateLimits?.sevenDay {
            limits.append(UsageLimit(
                source: "claude.secondary",
                account: snapshot.email,
                title: "Claude Code · " + localized("limit.week"),
                used: window.usedPercent,
                reset: window.resetsAt
            ))
        }
        if let spend = snapshot.rateLimits?.spend {
            limits.append(UsageLimit(
                source: "claude.spend",
                account: snapshot.email,
                title: "Claude Code · " + claudeSpendTitle(spend.period),
                used: spend.usedPercent,
                reset: spend.resetsAt
            ))
        }
        return limits
    }

    func makeContent() -> AnyView {
        guard let snapshot else { return AnyView(EmptyView()) }
        return AnyView(ClaudeUsagePanel(snapshot: snapshot, preferences: preferences, statusline: statusline))
    }

    func menuBar(remaining: Bool) -> ProviderMenuBar {
        guard let limits = snapshot?.rateLimits else {
            return ProviderMenuBar(text: "—", help: "Claude Code")
        }
        let now = Date()
        let primary = menuBarPercent(ClaudeUsageMath.effectivePercent(limits.fiveHour, now: now), remaining: remaining)
        let secondary = menuBarPercent(ClaudeUsageMath.effectivePercent(limits.sevenDay, now: now), remaining: remaining)
        let text: String
        switch (primary.map(Format.percentShort), secondary.map(Format.percentShort)) {
        case let (p?, s?): text = "\(p) · \(s)"
        case let (p?, nil): text = p
        case let (nil, s?): text = localized("menu.week", s)
        case (nil, nil): text = "—"
        }
        let help = localized(
            remaining ? "menu.claudeRemaining" : "menu.claudeHelp",
            primary.map(Format.percent) ?? "—",
            secondary.map(Format.percent) ?? "—"
        )
        return ProviderMenuBar(text: text, help: help)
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
