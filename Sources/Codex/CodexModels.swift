import Foundation

enum CodexPeriod: String, CaseIterable, Identifiable {
    case fiveHours = "5ч"
    case week = "7д"
    case month = "30д"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fiveHours: return "5 часов"
        case .week: return "7 дней"
        case .month: return "30 дней"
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

    /// Новые входные токены без попаданий в кэш.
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
    let limitsAreLive: Bool
    let hasLocalData: Bool
    let sessionsCount: Int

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
