import Foundation
import Combine
import SwiftUI

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var language = AppLanguage.current {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: AppLanguage.preferenceKey) }
    }

    @Published var hiddenProviderIDs: Set<String> {
        didSet {
            guard oldValue != hiddenProviderIDs else { return }
            UserDefaults.standard.set(hiddenProviderIDs.sorted(), forKey: Keys.hiddenProviders)
        }
    }

    @Published var showRemaining = UserDefaults.standard.bool(forKey: Keys.remaining) {
        didSet { UserDefaults.standard.set(showRemaining, forKey: Keys.remaining) }
    }

    @Published var refreshInterval: TimeInterval {
        didSet {
            guard oldValue != refreshInterval else { return }
            UserDefaults.standard.set(refreshInterval, forKey: Keys.refreshInterval)
        }
    }

    private enum Keys {
        static let hiddenProviders = "menuBarHiddenProviders"
        static let legacyMenuBarMode = "menuBarMode"
        static let remaining = "menuBarShowRemaining"
        static let refreshInterval = "refreshInterval"
    }

    private init() {
        let defaults = UserDefaults.standard
        hiddenProviderIDs = Self.hiddenProviders(in: defaults)
        let saved = defaults.double(forKey: Keys.refreshInterval)
        refreshInterval = saved > 0 ? saved : 30
    }

    static func hiddenProviders(in defaults: UserDefaults) -> Set<String> {
        if let stored = defaults.stringArray(forKey: Keys.hiddenProviders) { return Set(stored) }
        switch defaults.string(forKey: Keys.legacyMenuBarMode) {
        case "cursor": return ["codex"]
        case "codex": return ["cursor"]
        default: return []
        }
    }

    func showsProvider(_ id: String) -> Bool {
        !hiddenProviderIDs.contains(id)
    }

    func setShowsProvider(_ id: String, _ shows: Bool) {
        if shows {
            hiddenProviderIDs.remove(id)
        } else {
            hiddenProviderIDs.insert(id)
        }
    }
}
