import Foundation
import Combine

@MainActor
final class CursorUsageStore: ObservableObject {
    static let shared = CursorUsageStore(preferences: CursorPreferences())

    @Published private(set) var snapshot: CursorSnapshot?
    @Published private var failure: Error?
    var errorMessage: String? { snapshot == nil ? failure?.localizedDescription : nil }
    var warningMessage: String? { snapshot == nil ? nil : failure?.localizedDescription }
    @Published private(set) var isLoading = false
    @Published var refreshInterval: TimeInterval = 30 {
        didSet {
            if oldValue != refreshInterval, started {
                restartTimer()
            }
        }
    }

    let preferences: CursorPreferences
    private let provider = CursorTokenProvider()
    private var timerTask: Task<Void, Never>?
    private var isRefreshing = false
    private var started = false

    init(preferences: CursorPreferences) {
        self.preferences = preferences
    }

    func start() {
        guard !started else { return }
        started = true
        restartTimer()
        refresh()
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        isLoading = true

        Task {
            defer {
                isRefreshing = false
                isLoading = false
            }
            do {
                let email = await provider.email()
                var token = try await provider.accessToken()
                do {
                    snapshot = try await CursorAPIClient(token: token).fetchSnapshot(email: email)
                } catch let error as CursorAPIError where error.isUnauthorized {
                    do {
                        token = try await provider.refreshAccessToken()
                    } catch {
                        token = try await provider.accessToken(forceReload: true)
                    }
                    snapshot = try await CursorAPIClient(token: token).fetchSnapshot(email: email)
                }
                failure = nil
                if snapshot != nil { UsageAlerts.shared.evaluate(alertLimits) }
            } catch {
                failure = error
            }
        }
    }

    func shutdown() {
        timerTask?.cancel()
        timerTask = nil
    }

    private func restartTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let interval = self?.refreshInterval else { break }
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                guard !Task.isCancelled else { break }
                self?.refresh()
            }
        }
    }
}
