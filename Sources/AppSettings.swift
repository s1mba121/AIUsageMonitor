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
        if let stored = defaults.stringArray(forKey: Keys.hiddenProviders) {
            hiddenProviderIDs = Set(stored)
        } else {
            switch defaults.string(forKey: Keys.legacyMenuBarMode) {
            case "cursor": hiddenProviderIDs = ["codex"]
            case "codex": hiddenProviderIDs = ["cursor"]
            default: hiddenProviderIDs = []
            }
        }
        let saved = defaults.double(forKey: Keys.refreshInterval)
        refreshInterval = saved > 0 ? saved : 30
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
