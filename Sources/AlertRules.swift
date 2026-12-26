import Foundation
import CryptoKit

struct UsageLimit {
    let source: String
    let account: String
    let title: String
    let used: Double?
    let reset: Date?

    var observedAt: Date?
    var weekly = false

    var providerID: String {
        source == "grok" ? "cursor" : String(source.prefix { $0 != "." })
    }

    var key: String {
        let digest = SHA256.hash(data: Data(account.lowercased().utf8))
        return "usageAlert.\(source).\(Data(digest).base64EncodedString())"
    }
}

struct AlertOptions: Codable, Equatable {
    enum Forecast: Int, Codable, CaseIterable {
        case off = 0, halfHour = 30, hour = 60, twoHours = 120
    }

    static let levels = [80, 90, 100]
    var thresholds = Set(levels)
    var mutedProviders = Set<String>()
    var restored = false
    var beforeReset = false
    var unusedWeekly = false
    var forecast: Forecast = .off
    var sound = false

    private static let key = "usageAlertOptions"

    static func load(from defaults: UserDefaults) -> Self {
        guard let data = defaults.data(forKey: key),
              let options = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return options
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    func reminderDate(for limit: UsageLimit) -> Date? {
        guard beforeReset, !mutedProviders.contains(limit.providerID),
              let used = limit.used, used.isFinite, used >= 100 else { return nil }
        return limit.reset?.addingTimeInterval(-5 * 60)
    }
}

enum AlertEvent: Equatable {
    case threshold(Int), restored, beforeReset, unusedWeekly, forecast(minutes: Int)
}

private struct UsagePace {
    private var samples: [(date: Date, used: Double)] = []
    private var end: Date?

    mutating func estimate(used: Double, observed: Date, reset: Date, now: Date) -> Int? {
        // A refresh can return the same cached snapshot. Only sample actual observations.
        guard observed <= now, now.timeIntervalSince(observed) <= 5 * 60 else { return nil }
        if let end, abs(end.timeIntervalSince(reset)) > 60 { samples.removeAll() }
        end = reset
        if let last = samples.last {
            guard observed >= last.date else { return nil }
            if used < last.used { samples.removeAll() }
            else if observed == last.date { return nil }
        }
        samples.removeAll { observed.timeIntervalSince($0.date) > 45 * 60 }
        samples.append((observed, used))
        guard let first = samples.first else { return nil }
        let span = observed.timeIntervalSince(first.date)
        let growth = used - first.used
        guard span >= 10 * 60, growth >= 3 else { return nil }
        let depletion = observed.addingTimeInterval(span * (100 - used) / growth)
        guard depletion > now, reset.timeIntervalSince(depletion) > 5 * 60 else { return nil }
        return Int(ceil(depletion.timeIntervalSince(now) / 60))
    }
}

final class AlertHistory {
    private let defaults: UserDefaults
    private var pace: [String: UsagePace] = [:]

    init(defaults: UserDefaults) { self.defaults = defaults }

    func clear() {
        pace.removeAll()
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("usageAlert.") {
            defaults.removeObject(forKey: key)
        }
    }

    func next(_ limit: UsageLimit, now: Date, options: AlertOptions) -> AlertEvent? {
        guard !options.mutedProviders.contains(limit.providerID),
              let used = limit.used, used.isFinite, used >= 0,
              (limit.reset ?? .distantFuture) > now else { return nil }

        let key = limit.key
        // Preserve the threshold and end keys written by 1.6.x.
        var state = defaults.dictionary(forKey: key) ?? [:]
        let end = state["end"] as? Date
        let changed = end.flatMap { old in limit.reset.map { abs(old.timeIntervalSince($0)) > 60 } } ?? false
        let wasHigh = state["high"] as? Bool ?? ((state["threshold"] as? Int ?? 0) >= 80)
        var dirty = false
        if changed || (end ?? .distantFuture) <= now || (end == nil && wasHigh && used < 80) {
            state = [:]
            pace[key] = nil
            dirty = true
            if options.restored && wasHigh && used < 80, let end, end <= now {
                state["restorePending"] = true
            }
        }
        if used >= 80 && state["high"] as? Bool != true {
            state["high"] = true
            state["restorePending"] = nil
            dirty = true
        }
        if !state.isEmpty && state["end"] == nil, let reset = limit.reset {
            state["end"] = reset
            dirty = true
        }
        if dirty { defaults.set(state, forKey: key) }

        var forecast: Int?
        if options.forecast != .off, used < 100, let reset = limit.reset, let observed = limit.observedAt {
            forecast = pace[key, default: UsagePace()].estimate(used: used, observed: observed, reset: reset, now: now)
        } else {
            pace[key] = nil
        }

        let sent = state["threshold"] as? Int ?? 0
        if let level = AlertOptions.levels.reversed().first(where: {
            options.thresholds.contains($0) && Double($0) <= used && $0 > sent
        }) { return .threshold(level) }

        if options.restored && state["restorePending"] as? Bool == true { return .restored }
        guard let reset = limit.reset else { return nil }
        if let date = options.reminderDate(for: limit), date <= now, state["soon"] == nil { return .beforeReset }
        if let forecast, forecast <= options.forecast.rawValue, state["forecast"] == nil {
            return .forecast(minutes: forecast)
        }
        if options.unusedWeekly && limit.weekly && used < 50 && reset.timeIntervalSince(now) <= 86400
            && state["weekly"] == nil {
            return .unusedWeekly
        }
        return nil
    }

    func record(_ event: AlertEvent, for limit: UsageLimit, now: Date) {
        var state = defaults.dictionary(forKey: limit.key) ?? [:]
        state["end"] = limit.reset
        switch event {
        case .threshold(let level):
            state["threshold"] = level
            // The threshold banner already includes the imminent reset time.
            if let reset = limit.reset, reset.timeIntervalSince(now) <= 300, (limit.used ?? 0) >= 100 {
                state["soon"] = true
            }
        case .restored: state["restorePending"] = nil
        case .beforeReset: state["soon"] = true
        case .unusedWeekly: state["weekly"] = true
        case .forecast: state["forecast"] = true
        }
        defaults.set(state, forKey: limit.key)
    }
}
