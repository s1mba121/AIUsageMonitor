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

struct ProviderMenuBar {
    let text: String
    let help: String
}

@MainActor
protocol UsageProvider: ObservableObject where ObjectWillChangePublisher == ObservableObjectPublisher {
    var descriptor: ProviderDescriptor { get }
    var refreshInterval: TimeInterval { get set }

    func start()
    func refresh()
    func shutdown()

    var isLoading: Bool { get }
    var hasContent: Bool { get }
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
    func menuBar(remaining: Bool) -> ProviderMenuBar
    func widgetContribution() -> WidgetSnapshot.Provider?
}

extension UsageProvider {
    var id: String { descriptor.id }
    var statusNote: String? { nil }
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

    func widgetSnapshot(language: AppLanguage) -> WidgetSnapshot {
        WidgetSnapshot(
            language: language.rawValue,
            providers: providers.compactMap { $0.widgetContribution() }
        )
    }
}
