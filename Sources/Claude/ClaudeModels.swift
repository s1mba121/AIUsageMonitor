import Foundation
import Combine

enum ClaudePeriod: String, CaseIterable, Identifiable {
    case fiveHours
    case week
    case month

    init?(saved: String?) {
        switch saved {
        case "5ч": self = .fiveHours
        case "7д": self = .week
        case "30д": self = .month
        default: self.init(rawValue: saved ?? "")
        }
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fiveHours: return localized("period.hours5")
        case .week: return localized("period.week")
        case .month: return localized("period.month")
        }
    }
}

@MainActor
final class ClaudePreferences: ObservableObject {
    static let periodKey = "provider.claude.period"

    @Published var period: ClaudePeriod {
        didSet { defaults.set(period.rawValue, forKey: Self.periodKey) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.defaults = defaults
        switch environment["CLAUDE_USAGE_PERIOD"] {
        case "5h", "fiveHours":
            period = .fiveHours
        case "month", "30d":
            period = .month
        case "week", "7d":
            period = .week
        default:
            period = ClaudePeriod(saved: defaults.string(forKey: Self.periodKey)) ?? .week
        }
    }
}

struct ClaudeTokenTotals: Equatable {
    var input: Int64 = 0
    var cacheWrite: Int64 = 0
    var cacheRead: Int64 = 0
    var output: Int64 = 0
    var requests: Int = 0

    var total: Int64 { input + cacheWrite + cacheRead + output }
    var billedInput: Int64 { input + cacheWrite }

    mutating func add(_ other: ClaudeTokenTotals) {
        input += other.input
        cacheWrite += other.cacheWrite
        cacheRead += other.cacheRead
        output += other.output
        requests += other.requests
    }
}

struct ClaudeModelUsage: Identifiable {
    var id: String { name }
    let name: String
    let tokens: Int64
}

struct ClaudePeriodUsage {
    var totals = ClaudeTokenTotals()
    var models: [ClaudeModelUsage] = []

    static let empty = ClaudePeriodUsage()
}

struct ClaudeRateWindow {
    let usedPercent: Double
    let resetsAt: Date
}

struct ClaudeSpendLimit {
    let usedPercent: Double
    let resetsAt: Date?
    let usedUSD: Double?
    let limitUSD: Double?
    let period: String?
}

struct ClaudeRateLimits {
    let fiveHour: ClaudeRateWindow?
    let sevenDay: ClaudeRateWindow?
    let spend: ClaudeSpendLimit?

    func current(observedAt: Date?, now: Date) -> Self? {
        guard let observedAt, (0..<3600).contains(now.timeIntervalSince(observedAt)) else { return nil }
        let five = fiveHour.flatMap { $0.resetsAt > now ? $0 : nil }
        let week = sevenDay.flatMap { $0.resetsAt > now ? $0 : nil }
        let cost = spend.flatMap { ($0.resetsAt ?? .distantFuture) > now ? $0 : nil }
        guard five != nil || week != nil || cost != nil else { return nil }
        return Self(fiveHour: five, sevenDay: week, spend: cost)
    }
}

struct ClaudeUsageRecord {
    let key: String
    let timestamp: Date
    let model: String
    let input: Int64
    let cacheWrite: Int64
    let cacheRead: Int64
    let output: Int64
    let sessionID: String

    var total: Int64 { input + cacheWrite + cacheRead + output }
}

struct ClaudeAccountSummary {
    var lifetimeTokens: Int64?
    var peakDailyTokens: Int64?
    var currentStreakDays: Int?
    var longestStreakDays: Int?
}

struct ClaudeDailyPoint: Identifiable {
    let id: String
    let date: Date
    let tokens: Int64
}

struct ClaudeSnapshot {
    let rateLimits: ClaudeRateLimits?
    let planName: String
    let email: String
    let fiveHours: ClaudePeriodUsage
    let week: ClaudePeriodUsage
    let month: ClaudePeriodUsage
    let daily: [ClaudeDailyPoint]
    let summary: ClaudeAccountSummary
    let updatedAt: Date
    let hasLocalData: Bool
    let sessionsCount: Int
    var ratesObservedAt: Date? = nil

    func currentLimits(at now: Date = Date()) -> ClaudeRateLimits? {
        rateLimits?.current(observedAt: ratesObservedAt, now: now)
    }

    func period(_ kind: ClaudePeriod) -> ClaudePeriodUsage {
        switch kind {
        case .fiveHours: return fiveHours
        case .week: return week
        case .month: return month
        }
    }
}

enum ClaudeUsageMath {
    static func effectivePercent(_ window: ClaudeRateWindow?, now: Date = Date()) -> Double? {
        guard let window else { return nil }
        if window.resetsAt <= now { return nil }
        return min(max(window.usedPercent, 0), 100)
    }

    static func effectivePercent(_ window: ClaudeSpendLimit?, now: Date = Date()) -> Double? {
        guard let window else { return nil }
        if let reset = window.resetsAt, reset <= now { return nil }
        return min(max(window.usedPercent, 0), 100)
    }
}

func claudeSpendTitle(_ period: String?) -> String {
    switch period?.lowercased() {
    case "daily": return localized("limit.spendDaily")
    case "weekly": return localized("limit.spendWeekly")
    case "monthly": return localized("limit.spendMonthly")
    default: return localized("limit.spend")
    }
}

enum ClaudePaths {
    static func homeDirectory(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        let raw = environment["HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? NSHomeDirectory()
        return URL(fileURLWithPath: raw, isDirectory: true)
    }

    static func configDirectory(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL? = nil
    ) -> URL {
        let home = home ?? homeDirectory(environment: environment)
        guard let raw = environment["CLAUDE_CONFIG_DIR"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return home.appendingPathComponent(".claude", isDirectory: true)
        }
        let expanded: String
        if raw == "~" {
            expanded = home.path
        } else if raw.hasPrefix("~/") {
            expanded = home.appendingPathComponent(String(raw.dropFirst(2))).path
        } else {
            expanded = raw
        }
        let path = expanded.hasPrefix("/") ? expanded : home.appendingPathComponent(expanded).path
        return URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
    }
}
