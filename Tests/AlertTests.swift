import Foundation
import UserNotifications

@MainActor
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
    var options = AlertOptions()
    for value in [nil, Double.nan, 79.9, -1] as [Double?] {
        precondition(history.next(limit(value, end), now: now, options: options) == nil)
    }
    precondition(history.next(limit(100, now), now: now, options: options) == nil)
    precondition(history.next(limit(80, end), now: now, options: options) == .threshold(80))
    precondition(history.next(limit(97, end), now: now, options: options) == .threshold(90))
    history.record(.threshold(90), for: limit(97, end), now: now)
    precondition(AlertHistory(defaults: defaults).next(limit(99, end), now: now, options: options) == nil)
    precondition(history.next(limit(85, end), now: now, options: options) == nil)
    precondition(history.next(limit(90, end, "another"), now: now, options: options) == .threshold(90))
    precondition(history.next(limit(80, end, "test", "codex.primary"), now: now, options: options) == .threshold(80))
    precondition(history.next(limit(100, end), now: now, options: options) == .threshold(100))
    history.record(.threshold(100), for: limit(100, end), now: now)
    precondition(history.next(limit(101, end), now: now, options: options) == nil)
    precondition(history.next(limit(85, end.addingTimeInterval(3600)), now: end, options: options) == .threshold(80))
    history.record(.threshold(80), for: limit(80, nil), now: now)
    precondition(history.next(limit(81, nil), now: now, options: options) == nil)
    precondition(history.next(limit(1, nil), now: now, options: options) == nil)
    precondition(history.next(limit(80, nil), now: now, options: options) == .threshold(80))

    let legacy = limit(95, end, "legacy")
    defaults.set(["end": end, "threshold": 90], forKey: legacy.key)
    precondition(history.next(legacy, now: now, options: options) == nil)
    options.thresholds = [80]
    precondition(history.next(limit(100, end, "lower"), now: now, options: options) == .threshold(80))
    options.thresholds = []
    options.restored = true
    let full = limit(100, end, "full", "grok")
    precondition(full.providerID == "cursor")
    precondition(history.next(full, now: now, options: options) == nil)
    let low = limit(5, end.addingTimeInterval(3600), "full", "grok")
    let restarted = AlertHistory(defaults: defaults)
    precondition(restarted.next(low, now: end, options: options) == .restored)
    restarted.record(.restored, for: low, now: end)
    precondition(history.next(low, now: end, options: options) == nil)
    precondition(history.next(limit(5, end, "fresh"), now: now, options: options) == nil)

    // A downward correction is not confirmation of a reset.
    precondition(history.next(limit(81, nil, "unknown"), now: now, options: options) == nil)
    precondition(history.next(limit(79, nil, "unknown"), now: now, options: options) == nil)
    precondition(history.next(limit(98, end, "same"), now: now, options: options) == nil)
    precondition(history.next(limit(12, end, "same"), now: now, options: options) == nil)

    options.beforeReset = true
    let exhausted = limit(100, end, "remind", "claude.primary")
    let fire = end.addingTimeInterval(-300)
    precondition(options.reminderDate(for: exhausted) == fire)
    precondition(options.reminderDate(for: limit(99, end)) == nil)
    precondition(history.next(exhausted, now: fire.addingTimeInterval(-1), options: options) == nil)
    precondition(history.next(exhausted, now: fire, options: options) == .beforeReset)
    restarted.record(.beforeReset, for: exhausted, now: fire)
    precondition(history.next(exhausted, now: fire.addingTimeInterval(5), options: options) == nil)
    precondition(history.next(exhausted, now: end, options: options) == nil)
    options.mutedProviders = ["claude", "cursor"]
    precondition(options.reminderDate(for: exhausted) == nil && options.reminderDate(for: full) == nil)
    options.thresholds = [100]
    precondition(history.next(full, now: now, options: options) == nil)
    options.mutedProviders = []
    let imminent = limit(100, end, "imminent")
    precondition(history.next(imminent, now: fire, options: options) == .threshold(100))
    history.record(.threshold(100), for: imminent, now: fire)
    precondition(history.next(imminent, now: fire, options: options) == nil)

    options.unusedWeekly = true
    var weekly = limit(49, now.addingTimeInterval(86400), "weekly@example.invalid", "codex.secondary")
    precondition(history.next(weekly, now: now, options: options) == nil)
    weekly.weekly = true
    precondition(history.next(weekly, now: now.addingTimeInterval(-1), options: options) == nil)
    precondition(history.next(weekly, now: now, options: options) == .unusedWeekly)
    history.record(.unusedWeekly, for: weekly, now: now)
    precondition(restarted.next(weekly, now: now, options: options) == nil)
    var half = limit(50, end, "half")
    half.weekly = true
    precondition(history.next(half, now: now, options: options) == nil)

    options.forecast = .halfHour
    func sample(_ used: Double, _ seconds: Double, _ reset: Date = end) -> UsageLimit {
        var result = limit(used, reset, "forecast", "codex.primary")
        result.observedAt = now.addingTimeInterval(seconds)
        return result
    }
    let later = now.addingTimeInterval(600)
    precondition(history.next(sample(70, 0), now: now, options: options) == nil)
    precondition(history.next(sample(80, 0), now: later, options: options) == nil)
    precondition(history.next(sample(79, 590), now: later, options: options) == nil)
    precondition(history.next(sample(80, 600), now: later, options: options) == .forecast(minutes: 20))
    history.record(.forecast(minutes: 20), for: sample(80, 600), now: later)
    precondition(history.next(sample(90, 900), now: now.addingTimeInterval(900), options: options) == nil)
    let short = now.addingTimeInterval(2000)
    precondition(history.next(sample(70, 0, short), now: now, options: options) == nil)
    precondition(history.next(sample(80, 600, short), now: later, options: options) == nil)
    let pace = AlertHistory(defaults: defaults)
    let distant = now.addingTimeInterval(10800)
    precondition(pace.next(sample(60, 0, distant), now: now, options: options) == nil)
    precondition(pace.next(sample(62, 600, distant), now: later, options: options) == nil)
    precondition(pace.next(sample(65, 660, distant), now: now.addingTimeInterval(660), options: options) == nil)
    options.forecast = .twoHours
    precondition(pace.next(sample(66, 720, distant), now: now.addingTimeInterval(720), options: options) == .forecast(minutes: 68))
    precondition(pace.next(sample(60, 750, distant), now: now.addingTimeInterval(750), options: options) == nil)
    precondition(pace.next(sample(90, 3000, distant), now: now.addingTimeInterval(3600), options: options) == nil)
    precondition(pace.next(sample(90, 3600, distant), now: now.addingTimeInterval(3600), options: options) == nil)
    options.sound = true
    options.mutedProviders = ["codex"]
    options.save(to: defaults)
    precondition(AlertOptions.load(from: defaults) == options)
    let body = AlertEvent.unusedWeekly.body(for: weekly, now: now)
    precondition(body.contains("51%"))
    let content = UsageAlerts.content(title: "Test", body: body, providerID: weekly.providerID, sound: true)
    precondition(content.sound != nil && content.userInfo["providerID"] as? String == "codex")
    precondition(content.userInfo.count == 1 && !body.contains("@example.invalid"))
    precondition(UsageAlerts.content(title: "", body: "", providerID: nil, sound: false).sound == nil)
    history.clear()
    precondition(defaults.dictionary(forKey: legacy.key) == nil)
    precondition(AlertOptions.load(from: defaults) == options)
    precondition(history.next(legacy, now: now, options: AlertOptions()) == .threshold(90))
    print("Passed usage alert checks")
}
