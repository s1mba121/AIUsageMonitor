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

    var account: (plan: String, email: String)? { snapshot.map { ($0.planName, $0.email) } }
    var hasUsageData: Bool { snapshot?.hasLocalData == true || snapshot?.currentLimits() != nil }
    var hasContent: Bool { snapshot != nil }
    var updatedAt: Date? { snapshot?.ratesObservedAt ?? snapshot?.updatedAt }
    var errorIcon: String { "exclamationmark.triangle" }
    var errorTitle: String { localized("claude.loadError") }
    var loadingTitle: String { localized("claude.loading") }
    var loadingHint: String { localized("claude.loadingHint") }
    var refreshHelp: String { localized("refresh.claude") }
    var statusNote: String? { localized("refresh.local") }

    var alertLimits: [UsageLimit] {
        guard let snapshot, let rates = snapshot.currentLimits() else { return [] }
        var limits: [UsageLimit] = []
        if let window = rates.fiveHour {
            limits.append(UsageLimit(
                source: "claude.primary",
                account: snapshot.email,
                title: "Claude Code · " + localized("period.hours5"),
                used: window.usedPercent,
                reset: window.resetsAt, observedAt: snapshot.ratesObservedAt
            ))
        }
        if let window = rates.sevenDay {
            limits.append(UsageLimit(
                source: "claude.secondary",
                account: snapshot.email,
                title: "Claude Code · " + localized("limit.week"),
                used: window.usedPercent,
                reset: window.resetsAt, observedAt: snapshot.ratesObservedAt, weekly: true
            ))
        }
        if let spend = rates.spend {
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

    var connectionControls: AnyView? { AnyView(ClaudeStatuslineSetupBox(statusline: statusline)) }

    func widgetContribution() -> WidgetSnapshot.Provider? {
        snapshot?.widgetContribution(for: descriptor)
    }
}