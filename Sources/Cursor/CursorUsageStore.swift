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

    let preferences: CursorPreferences
    private let provider = CursorTokenProvider()
    private var isRefreshing = false

    init(preferences: CursorPreferences) {
        self.preferences = preferences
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
}
