import Foundation
import Combine
import SwiftUI

enum SourceTab: String, CaseIterable, Identifiable {
    case cursor
    case codex

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cursor: return "Cursor"
        case .codex: return "Codex"
        }
    }

    var icon: String {
        switch self {
        case .cursor: return "cursorarrow.rays"
        case .codex: return "chevron.left.forwardslash.chevron.right"
        }
    }

    var gradient: LinearGradient {
        switch self {
        case .cursor:
            return LinearGradient(
                colors: [
                    Color(red: 0.35, green: 0.30, blue: 0.95),
                    Color(red: 0.62, green: 0.25, blue: 0.85),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .codex:
            return LinearGradient(
                colors: [
                    Color(red: 0.07, green: 0.62, blue: 0.55),
                    Color(red: 0.06, green: 0.42, blue: 0.78),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

enum MenuBarMode: String, CaseIterable, Identifiable {
    case cursor
    case codex
    case both

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cursor: return "Cursor"
        case .codex: return "Codex"
        case .both: return "Оба"
        }
    }

    var icon: String {
        switch self {
        case .cursor: return "cursorarrow.rays"
        case .codex: return "chevron.left.forwardslash.chevron.right"
        case .both: return "square.split.2x1"
        }
    }

    var showsCursor: Bool { self != .codex }
    var showsCodex: Bool { self != .cursor }

    /// Куда переключиться, если пользователь убрал один из индикаторов из строки меню.
    func modeAfterHiding(_ tab: SourceTab) -> MenuBarMode {
        switch (self, tab) {
        case (.cursor, .cursor): return .codex
        case (.both, .cursor): return .codex
        case (.codex, .codex): return .cursor
        case (.both, .codex): return .cursor
        default: return self
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var menuBarMode: MenuBarMode {
        didSet {
            guard oldValue != menuBarMode else { return }
            UserDefaults.standard.set(menuBarMode.rawValue, forKey: Keys.menuBarMode)
        }
    }

    @Published var refreshInterval: TimeInterval {
        didSet {
            guard oldValue != refreshInterval else { return }
            UserDefaults.standard.set(refreshInterval, forKey: Keys.refreshInterval)
            syncStores()
        }
    }

    private enum Keys {
        static let menuBarMode = "menuBarMode"
        static let refreshInterval = "refreshInterval"
    }

    private init() {
        let defaults = UserDefaults.standard
        let modeRaw = defaults.string(forKey: Keys.menuBarMode) ?? ""
        menuBarMode = MenuBarMode(rawValue: modeRaw) ?? .both
        let saved = defaults.double(forKey: Keys.refreshInterval)
        refreshInterval = saved > 0 ? saved : 30
    }

    func syncStores() {
        CursorUsageStore.shared.refreshInterval = refreshInterval
        CodexUsageStore.shared.refreshInterval = refreshInterval
    }
}
