import Foundation
import Combine

enum AuthInfo {
    static func email() -> String {
        let path = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/auth.json").path
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tokens = root["tokens"] as? [String: Any],
              let idToken = tokens["id_token"] as? String else { return "" }
        let parts = idToken.split(separator: ".")
        guard parts.count > 1 else { return "" }
        var payload = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while payload.count % 4 != 0 { payload += "=" }
        guard let payloadData = Data(base64Encoded: payload),
              let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any] else {
            return ""
        }
        return json["email"] as? String ?? ""
    }
}

@MainActor
final class CodexUsageStore: ObservableObject {
    static let shared = CodexUsageStore(preferences: CodexPreferences())

    @Published private(set) var snapshot: CodexSnapshot?
    @Published private var failure: Error?
    var errorMessage: String? { snapshot == nil ? failure?.localizedDescription : nil }
    var warningMessage: String? {
        guard snapshot != nil, let failure else { return nil }
        return localized("codex.refreshError", failure.localizedDescription)
    }
    @Published private(set) var isLoading = false
    @Published var refreshInterval: TimeInterval = 30 {
        didSet {
            if oldValue != refreshInterval, started {
                restartTimer()
            }
        }
    }

    let preferences: CodexPreferences
    private let reader = CodexSessionReader()
    private let appServer = CodexAppServerClient()
    private var timerTask: Task<Void, Never>?
    private var isRefreshing = false
    private var started = false

    private var liveLimits: CodexRateLimits?
    private var liveLimitsAt: Date?
    private var liveUsage: CodexAccountUsage?
    private var liveUsageAt: Date?

    init(preferences: CodexPreferences) {
        self.preferences = preferences
    }

    func start() {
        guard !started else { return }
        started = true
        restartTimer()
        refresh()
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        isLoading = true

        Task { [weak self] in
            guard let self else { return }

            let local = await self.reader.read()
            let email = AuthInfo.email()

            let localSnapshot = self.buildSnapshot(local: local, email: email, now: Date())
            self.snapshot = localSnapshot
            if localSnapshot != nil, case .noData? = self.failure as? CodexAppServerError {
                self.failure = nil
            }

            do {
                let live = try await self.appServer.fetchLive()
                let fetchedAt = Date()
                self.liveLimits = live.rateLimits
                self.liveLimitsAt = fetchedAt
                if let usage = live.usage {
                    self.liveUsage = usage
                    self.liveUsageAt = fetchedAt
                }
                let fresh = self.buildSnapshot(local: local, email: email, now: Date())
                if let fresh {
                    self.snapshot = fresh
                }
                self.failure = self.snapshot == nil ? CodexAppServerError.noData : nil
            } catch {
                self.failure = error
            }

            if self.snapshot != nil {
                UsageAlerts.shared.evaluate(self.alertLimits)
            }
            self.isLoading = false
            self.isRefreshing = false
        }
    }

    func shutdown() {
        timerTask?.cancel()
        timerTask = nil
        appServer.stop()
    }

    private func restartTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let interval = self?.refreshInterval else { break }
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                guard !Task.isCancelled else { break }
                self?.refresh()
            }
        }
    }

    private func chooseLimits(local: CodexLocalData, now: Date) -> (limits: CodexRateLimits?, live: Bool) {
        if let live = liveLimits, let liveAt = liveLimitsAt, now.timeIntervalSince(liveAt) < 3600 {
            if let localAt = local.latestRateLimitsAt,
               let localLimits = local.latestRateLimits,
               localAt > liveAt {
                return (localLimits, false)
            }
            return (live, true)
        }
        return (local.latestRateLimits, false)
    }

    private func buildSnapshot(local: CodexLocalData, email: String, now: Date) -> CodexSnapshot? {
        let chosen = chooseLimits(local: local, now: now)
        let limits = chosen.limits

        let usageIsFresh: Bool = {
            guard liveUsage != nil, let at = liveUsageAt else { return false }
            return now.timeIntervalSince(at) < 6 * 3600
        }()
        let usage = usageIsFresh ? liveUsage : nil
        let hasLocal = !local.records.isEmpty

        guard hasLocal || limits != nil || usage != nil else { return nil }

        let fiveStart = windowStart(limits?.primary, fallbackHours: 5, now: now)
        let weekStart = windowStart(limits?.secondary, fallbackHours: 24 * 7, now: now)
        let monthStart = now.addingTimeInterval(-30 * 24 * 3600)

        let five = Self.aggregate(local.records, from: fiveStart, to: now)
        let week = Self.aggregate(local.records, from: weekStart, to: now)
        let month = Self.aggregate(local.records, from: monthStart, to: now)

        var localDaily: [String: Int64] = [:]
        for record in local.records {
            localDaily[Format.dayKey(record.timestamp), default: 0] += record.total
        }
        var mergedDaily = localDaily
        if let usage {
            for (key, value) in usage.daily {
                mergedDaily[key] = max(mergedDaily[key] ?? 0, value)
            }
        }

        var summary = Self.localSummary(records: local.records, daily: mergedDaily, now: now)
        if let usage {
            summary.isAccountWide = true
            if let value = usage.lifetimeTokens { summary.lifetimeTokens = value }
            if let value = usage.peakDailyTokens { summary.peakDailyTokens = value }
            if let value = usage.currentStreakDays { summary.currentStreakDays = value }
            if let value = usage.longestStreakDays { summary.longestStreakDays = value }
            if let value = usage.longestRunningTurnSec { summary.longestRunningTurnSec = value }
        }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var points: [CodexDailyPoint] = []
        for offset in stride(from: 13, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let key = Format.dayKey(day)
            points.append(CodexDailyPoint(id: key, date: day, tokens: mergedDaily[key] ?? 0))
        }

        let sessions = Set(local.records.map(\.sessionID).filter { !$0.isEmpty }).count

        return CodexSnapshot(
            rateLimits: limits,
            planName: Self.planDisplay(limits?.planType),
            email: email,
            fiveHours: five,
            week: week,
            month: month,
            daily: points,
            summary: summary,
            updatedAt: now,
            limitsAreLive: chosen.live,
            hasLocalData: hasLocal,
            sessionsCount: sessions,
            limitsObservedAt: chosen.live ? liveLimitsAt : local.latestRateLimitsAt
        )
    }

    private func windowStart(_ window: CodexRateWindow?, fallbackHours: Double, now: Date) -> Date {
        if let window, window.resetsAt > now {
            let minutes = window.windowMinutes > 0 ? window.windowMinutes : Int(fallbackHours * 60)
            let start = window.resetsAt.addingTimeInterval(-Double(minutes) * 60)
            return min(start, now)
        }
        return now.addingTimeInterval(-fallbackHours * 3600)
    }

    private static func planDisplay(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "ChatGPT Codex" }
        switch raw.lowercased() {
        case "plus": return "ChatGPT Plus"
        case "pro": return "ChatGPT Pro"
        case "team": return "ChatGPT Team"
        case "business": return "ChatGPT Business"
        case "enterprise": return "ChatGPT Enterprise"
        case "free": return "ChatGPT Free"
        case "edu": return "ChatGPT Edu"
        default: return "ChatGPT " + raw.capitalized
        }
    }

    private static func aggregate(_ records: [CodexUsageRecord], from: Date, to: Date) -> CodexPeriodUsage {
        var totals = CodexTokenTotals()
        var byModel: [String: Int64] = [:]
        for record in records where record.timestamp >= from && record.timestamp <= to {
            totals.input += record.input
            totals.cached += record.cached
            totals.output += record.output
            totals.reasoning += record.reasoning
            totals.total += record.total
            totals.requests += 1
            byModel[record.model, default: 0] += record.total
        }
        let models = byModel
            .filter { $0.value > 0 }
            .map { CodexModelUsage(name: $0.key, tokens: $0.value) }
            .sorted {
                if $0.tokens == $1.tokens { return $0.name < $1.name }
                return $0.tokens > $1.tokens
            }
        return CodexPeriodUsage(totals: totals, models: models)
    }

    private static func localSummary(records: [CodexUsageRecord], daily: [String: Int64], now: Date) -> CodexAccountSummary {
        var summary = CodexAccountSummary()
        summary.lifetimeTokens = records.reduce(Int64(0)) { $0 + $1.total }
        summary.peakDailyTokens = daily.values.max() ?? 0

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        func tokens(on day: Date) -> Int64 {
            daily[Format.dayKey(day)] ?? 0
        }

        var cursor = today
        if tokens(on: cursor) == 0,
           let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) {
            cursor = yesterday
        }
        var current = 0
        while tokens(on: cursor) > 0 {
            current += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
            if current > 3650 { break }
        }
        summary.currentStreakDays = current

        let activeDays = daily
            .filter { $0.value > 0 }
            .compactMap { Format.dayDate($0.key) }
            .sorted()
        var longest = 0
        var run = 0
        var previousDay: Date?
        for day in activeDays {
            if let previousDay,
               let next = calendar.date(byAdding: .day, value: 1, to: previousDay),
               calendar.isDate(next, inSameDayAs: day) {
                run += 1
            } else {
                run = 1
            }
            longest = max(longest, run)
            previousDay = day
        }
        summary.longestStreakDays = longest
        return summary
    }
}
