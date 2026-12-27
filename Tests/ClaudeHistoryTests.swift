import Foundation

func checkClaudeHistory() {
    let now = Calendar.current.startOfDay(for: Date())
    let days = [-5, -4, -3, -1, 0, 0]
    let records = days.enumerated().map { index, offset in
        ClaudeUsageRecord(key: String(index), timestamp: Calendar.current.date(byAdding: .day, value: offset, to: now)!,
                          model: index == 5 ? "b" : "a", input: 1, cacheWrite: 2, cacheRead: 3, output: 4, sessionID: "s")
    }
    let period = ClaudeUsageMath.aggregate(records, from: records[3].timestamp, to: now)
    precondition(period.totals.total == 30 && period.totals.requests == 3)
    precondition(period.models.map(\.tokens) == [20, 10])
    let daily = ClaudeUsageMath.dailyTotals(records, now: now)
    let summary = ClaudeUsageMath.localSummary(records: records, daily: daily, now: now)
    precondition(summary.currentStreakDays == 2 && summary.longestStreakDays == 3)
    precondition(summary.peakDailyTokens == 20 && summary.lifetimeTokens == 60)
    var history = SessionHistory()
    history.add(day: Calendar.current.date(byAdding: .day, value: -45, to: now)!, tokens: 75, session: "s")
    let combined = ClaudeUsageMath.dailyTotals(records, now: now, history: history)
    let all = ClaudeUsageMath.localSummary(records: records, daily: combined, now: now, history: history)
    precondition(all.lifetimeTokens == 135 && all.peakDailyTokens == 75 && all.currentStreakDays == 2)
    precondition(history.sessionCount(including: ["s", "other", "other", ""]) == 2)
    print("Passed Claude period, model, daily and streak checks")
}
