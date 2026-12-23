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
        case .both: return localized("menu.both")
        }
    }

    var menuIcon: Image {
        switch self {
        case .cursor: return SourceTab.cursor.menuIcon
        case .codex: return SourceTab.codex.menuIcon
        case .both: return Image(systemName: "square.split.2x1")
        }
    }

    var showsCursor: Bool { self != .codex }
    var showsCodex: Bool { self != .cursor }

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

    @Published var language = AppLanguage.current {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: AppLanguage.preferenceKey) }
    }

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

    @Published var showRemaining = UserDefaults.standard.bool(forKey: Keys.remaining) {
        didSet { UserDefaults.standard.set(showRemaining, forKey: Keys.remaining) }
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
        static let remaining = "menuBarShowRemaining"
        static let menuBarMode = "menuBarMode"
        static let refreshInterval = "refreshInterval"
    }

    private init() {
        let defaults = UserDefaults.standard
        let env = ProcessInfo.processInfo.environment
        cursorPeriod = env["CURSOR_USAGE_PERIOD"] == "monthly" ? .monthly :
            CursorPeriod(saved: defaults.string(forKey: Keys.cursorPeriod)) ?? .weekly
        switch env["CODEX_USAGE_PERIOD"] {
        case "5h", "fiveHours": codexPeriod = .fiveHours
        case "month", "30d": codexPeriod = .month
        default: codexPeriod = CodexPeriod(saved: defaults.string(forKey: Keys.codexPeriod)) ?? .week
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
