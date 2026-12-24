import Foundation
import Combine

enum CursorPeriod: String, CaseIterable, Identifiable {
    case weekly
    case monthly

    init?(saved: String?) {
        switch saved {
        case "Этот цикл": self = .weekly
        case "30 дней": self = .monthly
        default: self.init(rawValue: saved ?? "")
        }
    }

    var title: String { self == .weekly ? localized("period.cycle") : localized("period.month") }

    var id: String { rawValue }
}

@MainActor
final class CursorPreferences: ObservableObject {
    static let periodKey = "provider.cursor.period"
    private static let legacyKey = "cursorPeriod"

    @Published var period: CursorPeriod {
        didSet { defaults.set(period.rawValue, forKey: Self.periodKey) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.defaults = defaults
        if environment["CURSOR_USAGE_PERIOD"] == "monthly" {
            period = .monthly
        } else {
            period = CursorPeriod(saved: defaults.string(forKey: Self.periodKey))
                ?? CursorPeriod(saved: defaults.string(forKey: Self.legacyKey))
                ?? .weekly
        }
    }
}

struct CursorTokenTotals {
    var input: Int64 = 0
    var output: Int64 = 0
    var cacheRead: Int64 = 0
    var costCents: Double = 0

    var total: Int64 { input + output + cacheRead }

    mutating func add(_ other: CursorTokenTotals) {
        input += other.input
        output += other.output
        cacheRead += other.cacheRead
        costCents += other.costCents
    }
}

struct CursorModelUsage: Identifiable {
    var id: String { name }
    let name: String
    let tokens: Int64
    let costCents: Double
}

struct CursorPeriodUsage {
    var totals = CursorTokenTotals()
    var models: [CursorModelUsage] = []
    var requests: Int = 0

    static let empty = CursorPeriodUsage()
}

struct CursorSnapshot {
    let percent: Double?
    let periodStart: Date
    let resetAt: Date?
    let planName: String
    let email: String
    let weekly: CursorPeriodUsage
    let monthly: CursorPeriodUsage
    let prepaidCents: Double
    let onDemandSpentCents: Double
    let hasAvailableUsage: Bool
    let updatedAt: Date
    var isGrokPool = true

    var limitTitle: String { isGrokPool ? localized("limit.grok") : localized("limit.cursor") }

    func effectivePercent(now: Date) -> Double? {
        if let resetAt, resetAt <= now { return nil }
        return percent
    }

    func period(_ kind: CursorPeriod) -> CursorPeriodUsage {
        switch kind {
        case .weekly: return weekly
        case .monthly: return monthly
        }
    }
}
