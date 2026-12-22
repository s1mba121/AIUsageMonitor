import Foundation

func checkUsageAlerts() {
    let suite = "aiusage.alert-tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let history = AlertHistory(defaults: defaults)
    let now = Date()
    let end = now.addingTimeInterval(3600)
    func limit(_ used: Double?, _ reset: Date?, _ account: String = "test", _ source: String = "cursor") -> UsageLimit {
        UsageLimit(source: source, account: account, title: "", used: used, reset: reset)
    }
    for value in [nil, Double.nan, 79.9, -1] as [Double?] {
        precondition(history.next(limit(value, end), now: now) == nil)
    }
    precondition(history.next(limit(100, now), now: now) == nil)
    precondition(history.next(limit(80, end), now: now) == 80)
    precondition(history.next(limit(97, end), now: now) == 90)
    history.record(90, for: limit(97, end))
    precondition(AlertHistory(defaults: defaults).next(limit(99, end), now: now) == nil)
    precondition(history.next(limit(85, end), now: now) == nil)
    precondition(history.next(limit(90, end, "another"), now: now) == 90)
    precondition(history.next(limit(80, end, "test", "codex.primary"), now: now) == 80)
    precondition(history.next(limit(100, end), now: now) == 100)
    history.record(100, for: limit(100, end))
    precondition(history.next(limit(101, end), now: now) == nil)
    precondition(history.next(limit(85, end.addingTimeInterval(3600)), now: end) == 80)
    history.record(80, for: limit(80, nil))
    precondition(history.next(limit(81, nil), now: now) == nil)
    precondition(history.next(limit(1, nil), now: now) == nil)
    precondition(history.next(limit(80, nil), now: now) == 80)
    print("Passed usage alert checks")
}
