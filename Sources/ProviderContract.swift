import Foundation
import SwiftUI
import Combine

struct ProviderDescriptor: Identifiable {
    let id: String
    let title: String
    let dashboard: URL
    let dashboardTitle: String
    let iconName: String
    let systemSymbol: String
    let appName: String?
    let colorIconName: String?
}

@MainActor
protocol UsageProvider: ObservableObject where ObjectWillChangePublisher == ObservableObjectPublisher {
    var descriptor: ProviderDescriptor { get }
    var account: (plan: String, email: String)? { get }
    var connectionControls: AnyView? { get }
    var refreshInterval: TimeInterval { get set }

    func start()
    func refresh()
    func shutdown()

    var isLoading: Bool { get }
    var hasContent: Bool { get }
    var hasUsageData: Bool { get }
    var updatedAt: Date? { get }
    var warningMessage: String? { get }
    var errorMessage: String? { get }
    var errorIcon: String { get }
    var errorTitle: String { get }
    var loadingTitle: String { get }
    var loadingHint: String { get }
    var statusNote: String? { get }
    var refreshHelp: String { get }

    var alertLimits: [UsageLimit] { get }

    func makeContent() -> AnyView
    func menuBarLimits(at now: Date) -> [MenuBarLimit]
    func widgetContribution() -> WidgetSnapshot.Provider?
}

extension UsageProvider {
    var id: String { descriptor.id }
    var hasUsageData: Bool { hasContent }
    var statusNote: String? { nil }
    var connectionControls: AnyView? { nil }
}

func menuBarPercent(_ used: Double?, remaining: Bool) -> Double? {
    guard let used else { return nil }
    return remaining ? min(100, max(0, 100 - used)) : used
}

@MainActor
final class ProviderRegistry: ObservableObject {
    let providers: [any UsageProvider]
    private var cancellables = Set<AnyCancellable>()

    init(providers: [any UsageProvider]) {
        self.providers = providers
        for provider in providers {
            provider.objectWillChange
                .sink { [weak self] _ in self?.objectWillChange.send() }
                .store(in: &cancellables)
        }
    }

    func provider(_ id: String) -> (any UsageProvider)? {
        providers.first { $0.id == id }
    }

    var initialProviderID: String {
        providers.first?.id ?? ""
    }

    var allAlertLimits: [UsageLimit] {
        providers.flatMap(\.alertLimits)
    }

    func start() {
        for provider in providers { provider.start() }
    }

    func refreshAll() {
        for provider in providers { provider.refresh() }
    }

    func shutdown() {
        for provider in providers { provider.shutdown() }
    }

    func configure(settings: AppSettings) {
        settings.$refreshInterval
            .sink { [weak self] interval in
                self?.providers.forEach { $0.refreshInterval = interval }
            }
            .store(in: &cancellables)
    }

    func widgetSnapshot(language: AppLanguage, options: WidgetOptions) -> WidgetSnapshot {
        var snapshot = WidgetSnapshot(language: language.rawValue)
        guard options.sharing else { return snapshot }
        snapshot.order = options.order
        snapshot.templates = options.templates
        for field in WidgetField.fields(in: self, order: []) where !options.hidden.contains(field.id) {
            snapshot.fieldTitles[field.id] = field.id == "cursor/quota" ? "Cursor / Grok" : field.title
        }
        snapshot.providers = providers.compactMap { provider in
            guard var contribution = provider.widgetContribution() else { return nil }
            contribution.gauges.removeAll { options.hidden.contains(provider.id + "/" + $0.id) }
            return contribution.gauges.isEmpty ? nil : contribution
        }
        return snapshot
    }
}

extension ClaudeSnapshot {
    func widgetContribution(for descriptor: ProviderDescriptor, now: Date = Date()) -> WidgetSnapshot.Provider? {
        guard let rates = currentLimits(at: now), let observed = ratesObservedAt else { return nil }
        var gauges: [WidgetSnapshot.Gauge] = []
        func append(_ id: String, _ title: String, _ used: Double?, _ reset: Date?) {
            if let limit = WidgetSnapshot.Limit(used, reset: reset, observed: observed) {
                gauges.append(.init(id: id, title: title, limit: limit))
            }
        }
        append("primary", localized("period.hours5"), ClaudeUsageMath.effectivePercent(rates.fiveHour, now: now),
               rates.fiveHour?.resetsAt)
        append("secondary", localized("limit.week"), ClaudeUsageMath.effectivePercent(rates.sevenDay, now: now),
               rates.sevenDay?.resetsAt)
        append("spend", localized("menuBar.spend"), ClaudeUsageMath.effectivePercent(rates.spend, now: now),
               rates.spend?.resetsAt)
        guard !gauges.isEmpty else { return nil }
        return .init(id: descriptor.id, title: descriptor.title, icon: descriptor.iconName,
                     symbol: descriptor.systemSymbol, gauges: gauges,
                     activity: WidgetSnapshot.Provider.activityLevels(daily.map(\.tokens)))
    }
}

extension CodexSnapshot {
    func widgetContribution(for descriptor: ProviderDescriptor) -> WidgetSnapshot.Provider? {
        let observed = limitsObservedAt ?? updatedAt
        var gauges: [WidgetSnapshot.Gauge] = []
        func append(_ id: String, _ title: String, _ window: CodexRateWindow?) {
            guard let window, let limit = WidgetSnapshot.Limit(window.usedPercent,
                                                                reset: window.resetsAt, observed: observed) else { return }
            gauges.append(.init(id: id, title: title, limit: limit))
        }
        append("primary", localized("period.hours5"), rateLimits?.primary)
        append("secondary", localized("limit.week"), rateLimits?.secondary)
        guard !gauges.isEmpty else { return nil }
        return WidgetSnapshot.Provider(
            id: descriptor.id,
            title: descriptor.title,
            icon: descriptor.iconName,
            symbol: descriptor.systemSymbol,
            gauges: gauges,
            activity: WidgetSnapshot.Provider.activityLevels(daily.map(\.tokens))
        )
    }
}
