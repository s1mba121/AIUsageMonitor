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

    var dashboard: URL {
        switch self {
        case .cursor: return URL(string: "https://cursor.com/dashboard")!
        case .codex: return URL(string: "https://chatgpt.com/settings/usage")!
        }
    }

    var accent: Color {
        switch self {
        case .cursor: return Color(red: 0.53, green: 0.40, blue: 0.98)
        case .codex: return Color(red: 0.0, green: 0.65, blue: 0.58)
        }
    }

    var highlight: Color {
        switch self {
        case .cursor: return Color(red: 0.78, green: 0.70, blue: 1)
        case .codex: return Color(red: 0.35, green: 0.96, blue: 0.82)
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

    @Published var cursorPeriod: CursorPeriod {
        didSet { UserDefaults.standard.set(cursorPeriod.rawValue, forKey: Keys.cursorPeriod) }
    }
    @Published var codexPeriod: CodexPeriod {
        didSet { UserDefaults.standard.set(codexPeriod.rawValue, forKey: Keys.codexPeriod) }
    }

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
        static let cursorPeriod = "cursorPeriod"
        static let codexPeriod = "codexPeriod"
        static let menuBarMode = "menuBarMode"
        static let refreshInterval = "refreshInterval"
    }

    private init() {
        let defaults = UserDefaults.standard
        let env = ProcessInfo.processInfo.environment
        cursorPeriod = env["CURSOR_USAGE_PERIOD"] == "monthly" ? .monthly :
            CursorPeriod(rawValue: defaults.string(forKey: Keys.cursorPeriod) ?? "") ?? .weekly
        switch env["CODEX_USAGE_PERIOD"] {
        case "5h", "fiveHours": codexPeriod = .fiveHours
        case "month", "30d": codexPeriod = .month
        default: codexPeriod = CodexPeriod(rawValue: defaults.string(forKey: Keys.codexPeriod) ?? "") ?? .week
        }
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
