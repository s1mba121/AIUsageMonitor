import Foundation

@MainActor
extension ProviderRegistry {
    static let shared = ProviderRegistry(providers: [
        CursorUsageStore.shared,
        CodexUsageStore.shared,
        ClaudeUsageStore.shared
    ])
}
