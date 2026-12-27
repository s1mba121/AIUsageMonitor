import Foundation
import AppKit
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
    func shutdown() {}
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
    private var schedule = Set<AnyCancellable>()
    private var timer: AnyCancellable?
    private var interval: TimeInterval = 30
    private var started = false
    private var active: Set<String>
    private var pendingWake = Set<String>()

    init(providers: [any UsageProvider]) {
        self.providers = providers
        active = Set(providers.map(\.id))
        for provider in providers {
            provider.objectWillChange
                .sink { [weak self, weak provider] _ in
                    self?.objectWillChange.send()
                    // @Published notifies before isLoading changes. Check completion on the next turn.
                    guard let self, let provider, self.pendingWake.contains(provider.id) else { return }
                    Task { @MainActor [weak self] in self?.finishWake(for: provider) }
                }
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
        guard !started else { return }
        started = true
        refreshAll()
        restartTimer()
    }

    func refreshAll() {
        for provider in providers where active.contains(provider.id) { provider.refresh() }
    }

    func shutdown() {
        started = false
        timer = nil
        schedule.removeAll()
        pendingWake.removeAll()
        for provider in providers { provider.shutdown() }
    }

    func configure(settings: AppSettings, workspace: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        schedule.removeAll()
        settings.$refreshInterval.removeDuplicates()
            .sink { [weak self] value in
                self?.interval = value
                self?.restartTimer()
            }
            .store(in: &schedule)
        settings.$hiddenProviderIDs.combineLatest(settings.$menuBar.map(\.order))
            .sink { [weak self] hidden, order in self?.updateVisibility(hidden, order: order) }
            .store(in: &schedule)
        workspace.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.didWake() }
            .store(in: &schedule)
    }

    private func restartTimer() {
        guard started else { return }
        timer = Timer.publish(every: interval, on: .main, in: .common)
            .autoconnect().sink { [weak self] _ in self?.refreshAll() }
    }

    private func updateVisibility(_ hidden: Set<String>, order: [String]) {
        let previous = active
        active = Set(providers.map(\.id)).subtracting(hidden)
        // Match MenuBarLayout's fallback for old settings with every provider disabled.
        if active.isEmpty, let first = order.first(where: { provider($0) != nil }) ?? providers.first?.id {
            active.insert(first)
        }
        pendingWake.formIntersection(active)
        guard started else { return }
        for item in providers where active.contains(item.id) != previous.contains(item.id) {
            if active.contains(item.id) { item.refresh() }
            else { item.shutdown() }
        }
    }

    private func didWake() {
        guard started else { return }
        restartTimer()
        for provider in providers where active.contains(provider.id) {
            if provider.isLoading { pendingWake.insert(provider.id) }
            else { provider.refresh() }
        }
    }

    private func finishWake(for provider: any UsageProvider) {
        guard !provider.isLoading, pendingWake.remove(provider.id) != nil else { return }
        provider.refresh()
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
