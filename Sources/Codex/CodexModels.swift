import Foundation
import Combine

enum CodexPeriod: String, CaseIterable, Identifiable {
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
final class CodexPreferences: ObservableObject {
    static let periodKey = "provider.codex.period"
    private static let legacyKey = "codexPeriod"

    @Published var period: CodexPeriod {
        didSet { defaults.set(period.rawValue, forKey: Self.periodKey) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.defaults = defaults
        switch environment["CODEX_USAGE_PERIOD"] {
        case "5h", "fiveHours":
            period = .fiveHours
        case "month", "30d":
            period = .month
        default:
            period = CodexPeriod(saved: defaults.string(forKey: Self.periodKey))
                ?? CodexPeriod(saved: defaults.string(forKey: Self.legacyKey))
                ?? .week
        }
    }
}

struct CodexTokenTotals {
    var input: Int64 = 0
    var cached: Int64 = 0
    var output: Int64 = 0
    var reasoning: Int64 = 0
    var total: Int64 = 0
    var requests: Int = 0

    var freshInput: Int64 { max(0, input - cached) }

    mutating func add(_ other: CodexTokenTotals) {
        input += other.input
        cached += other.cached
        output += other.output
        reasoning += other.reasoning
        total += other.total
        requests += other.requests
    }
}

struct CodexModelUsage: Identifiable {
    var id: String { name }
    let name: String
    let tokens: Int64
}

struct CodexPeriodUsage {
    var totals = CodexTokenTotals()
    var models: [CodexModelUsage] = []

    static let empty = CodexPeriodUsage()
}

struct CodexRateWindow {
    let usedPercent: Double
    let windowMinutes: Int
    let resetsAt: Date

    // App Server uses camelCase. Local session snapshots use snake_case.
    static func windows(in limits: [String: Any]) -> (CodexRateWindow?, CodexRateWindow?)? {
        let week = 7 * 24 * 60
        func number(_ value: Any?) -> Double? {
            guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                  n.doubleValue.isFinite else { return nil }
            return n.doubleValue
        }
        func parse(_ key: String, defaultMinutes: Int) -> CodexRateWindow? {
            guard let data = limits[key] as? [String: Any],
                  let reset = number(data["resetsAt"] ?? data["resets_at"]), reset > 0,
                  let used = number(data["usedPercent"] ?? data["used_percent"]), used >= 0 else { return nil }
            let duration = number(data["windowDurationMins"] ?? data["window_minutes"])
                .flatMap { Int(exactly: $0) } ?? 0
            return CodexRateWindow(usedPercent: used, windowMinutes: duration > 0 ? duration : defaultMinutes,
                                   resetsAt: Date(timeIntervalSince1970: reset))
        }
        let primary = parse("primary", defaultMinutes: 300)
        let secondary = parse("secondary", defaultMinutes: week)
        guard primary != nil || secondary != nil else { return nil }
        if primary?.windowMinutes == week {
            return (secondary?.windowMinutes == 300 ? secondary : nil, primary)
        }
        return (primary, secondary)
    }
}

struct CodexRateLimits {
    let primary: CodexRateWindow?
    let secondary: CodexRateWindow?
    let planType: String?
    let creditsBalance: String?
    let hasCredits: Bool
    let unlimitedCredits: Bool
    let resetCredits: Int
    let limitId: String?
}

struct CodexUsageRecord {
    let timestamp: Date
    let model: String
    let input: Int64
    let cached: Int64
    let output: Int64
    let reasoning: Int64
    let total: Int64
    let sessionID: String
}

struct CodexLocalData {
    let records: [CodexUsageRecord]
    let latestRateLimits: CodexRateLimits?
    let latestRateLimitsAt: Date?
    var history = SessionHistory()

    func chooseLimits(liveLimits: CodexRateLimits?, liveLimitsAt: Date?, now: Date,
                      refreshFailed: Bool = false) -> (limits: CodexRateLimits?, live: Bool, observedAt: Date?) {
        if let live = liveLimits, let liveAt = liveLimitsAt, now.timeIntervalSince(liveAt) < 3600 {
            if let localAt = latestRateLimitsAt,
               let localLimits = latestRateLimits,
               localAt > liveAt {
                return (localLimits, false, localAt)
            }
            return (live, !refreshFailed, liveAt)
        }
        return (latestRateLimits, false, latestRateLimitsAt)
    }

    static let empty = CodexLocalData(records: [], latestRateLimits: nil, latestRateLimitsAt: nil)
}

struct CodexAccountUsage {
    var lifetimeTokens: Int64?
    var peakDailyTokens: Int64?
    var currentStreakDays: Int?
    var longestStreakDays: Int?
    var longestRunningTurnSec: Int?
    var daily: [String: Int64] = [:]
}

struct CodexAccountSummary {
    var lifetimeTokens: Int64?
    var peakDailyTokens: Int64?
    var currentStreakDays: Int?
    var longestStreakDays: Int?
    var longestRunningTurnSec: Int?
    var isAccountWide = false
}

struct CodexDailyPoint: Identifiable {
    let id: String
    let date: Date
    let tokens: Int64
}

struct CodexSnapshot {
    let rateLimits: CodexRateLimits?
    let planName: String
    let email: String
    let fiveHours: CodexPeriodUsage
    let week: CodexPeriodUsage
    let month: CodexPeriodUsage
    let daily: [CodexDailyPoint]
    let summary: CodexAccountSummary
    let updatedAt: Date
    var limitsAreLive: Bool
    let hasLocalData: Bool
    let sessionsCount: Int
    var limitsObservedAt: Date? = nil

    func period(_ kind: CodexPeriod) -> CodexPeriodUsage {
        switch kind {
        case .fiveHours: return fiveHours
        case .week: return week
        case .month: return month
        }
    }
}

enum CodexUsageMath {
    static func isExpired(_ window: CodexRateWindow?, now: Date = Date()) -> Bool {
        guard let window else { return false }
        return window.resetsAt <= now
    }

    static func effectivePercent(_ window: CodexRateWindow?, now: Date = Date()) -> Double? {
        guard let window else { return nil }
        if isExpired(window, now: now) { return nil }
        return min(max(window.usedPercent, 0), 100)
    }
}
