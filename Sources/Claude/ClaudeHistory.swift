import Foundation

extension ClaudeUsageMath {
    static func dailyTotals(_ records: [ClaudeUsageRecord], now: Date, history: SessionHistory = SessionHistory()) -> [String: Int64] {
        var daily: [String: Int64] = [:]
        for (day, total) in history.days { daily[Format.dayKey(day), default: 0] += total }
        for record in records where record.timestamp <= now {
            daily[Format.dayKey(record.timestamp), default: 0] += record.total
        }
        return daily
    }

    static func aggregate(_ records: [ClaudeUsageRecord], from: Date, to: Date) -> ClaudePeriodUsage {
        var totals = ClaudeTokenTotals()
        var byModel: [String: Int64] = [:]
        // Session readers return records in ascending timestamp order.
        for record in records.reversed() {
            if record.timestamp < from { break }
            if record.timestamp > to { continue }
            totals.input += record.input
            totals.cacheWrite += record.cacheWrite
            totals.cacheRead += record.cacheRead
            totals.output += record.output
            totals.requests += 1
            byModel[record.model, default: 0] += record.total
        }
        let models = byModel
            .filter { $0.value > 0 }
            .map { ClaudeModelUsage(name: $0.key, tokens: $0.value) }
            .sorted {
                if $0.tokens == $1.tokens { return $0.name < $1.name }
                return $0.tokens > $1.tokens
            }
        return ClaudePeriodUsage(totals: totals, models: models)
    }

    static func localSummary(
        records: [ClaudeUsageRecord],
        daily: [String: Int64],
        now: Date,
        history: SessionHistory = SessionHistory()
    ) -> ClaudeAccountSummary {
        guard !records.isEmpty || !history.days.isEmpty else { return ClaudeAccountSummary() }
        var summary = ClaudeAccountSummary()
        summary.lifetimeTokens = records.reduce(history.lifetime) { $0 + $1.total }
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
