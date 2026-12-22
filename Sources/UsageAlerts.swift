import AppKit
import CryptoKit
import UserNotifications

struct UsageLimit {
    let source: String
    let account: String
    let title: String
    let used: Double?
    let reset: Date?

    var key: String {
        let digest = SHA256.hash(data: Data(account.lowercased().utf8))
        return "usageAlert.\(source).\(Data(digest).base64EncodedString())"
    }

    static func cursor(_ snapshot: CursorSnapshot) -> UsageLimit {
        UsageLimit(source: snapshot.isGrokPool ? "grok" : "cursor", account: snapshot.email,
                   title: snapshot.isGrokPool ? "Cursor · " + snapshot.limitTitle : snapshot.limitTitle, used: snapshot.percent, reset: snapshot.resetAt)
    }

    static func codex(_ snapshot: CodexSnapshot) -> [UsageLimit] {
        let limits = snapshot.rateLimits
        return [("primary", "period.hours5", limits?.primary), ("secondary", "limit.week", limits?.secondary)]
            .compactMap { source, title, window in
                guard let window else { return nil }
                return UsageLimit(source: "codex." + source, account: snapshot.email,
                                  title: "Codex · " + localized(title),
                                  used: window.usedPercent, reset: window.resetsAt)
            }
    }
}

struct AlertHistory {
    let defaults: UserDefaults

    func next(_ limit: UsageLimit, now: Date) -> Int? {
        guard let used = limit.used, used.isFinite, used >= 0, (limit.reset ?? .distantFuture) > now else { return nil }
        let previous = defaults.dictionary(forKey: limit.key)
        let end = previous?["end"] as? Date
        let newWindow = end.flatMap { old in limit.reset.map { abs(old.timeIntervalSince($0)) > 60 } } ?? false
        if newWindow || (end ?? .distantFuture) <= now {
            defaults.removeObject(forKey: limit.key)
        } else if end == nil && used < 80 && previous != nil {
            defaults.removeObject(forKey: limit.key)
        }
        let sent = defaults.dictionary(forKey: limit.key)?["threshold"] as? Int ?? 0
        return [100, 90, 80].first { Double($0) <= used && $0 > sent }
    }

    func record(_ threshold: Int, for limit: UsageLimit) {
        var entry: [String: Any] = ["threshold": threshold]
        entry["end"] = limit.reset
        defaults.set(entry, forKey: limit.key)
    }
}

@MainActor
final class UsageAlerts: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = UsageAlerts()
    private let history = AlertHistory(defaults: .standard)
    private var pending = Set<String>()
    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: "usageNotifications") {
        didSet { UserDefaults.standard.set(enabled, forKey: "usageNotifications") }
    }
    @Published private(set) var requesting = false

    func start() {
        UNUserNotificationCenter.current().delegate = self
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification, withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void) {
        completion([.banner, .list])
    }

    func setEnabled(_ value: Bool) {
        guard !requesting else { return }
        guard value else { enabled = false; return }
        requesting = true
        Task {
            defer { requesting = false }
            let center = UNUserNotificationCenter.current()
            enabled = (try? await center.requestAuthorization(options: [.alert])) == true
            guard enabled else {
                let alert = NSAlert()
                alert.messageText = localized("alerts.denied")
                alert.informativeText = localized("alerts.permission")
                alert.addButton(withTitle: localized("alerts.settings"))
                alert.addButton(withTitle: localized("alerts.cancel"))
                if alert.runModal() == .alertFirstButtonReturn,
                   let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
                return
            }
            if let cursor = CursorUsageStore.shared.snapshot { evaluate([.cursor(cursor)]) }
            if let codex = CodexUsageStore.shared.snapshot { evaluate(UsageLimit.codex(codex)) }
        }
    }

    func evaluate(_ limits: [UsageLimit]) {
        guard enabled else { return }
        for limit in limits {
            guard let threshold = history.next(limit, now: Date()), let used = limit.used,
                  pending.insert(limit.key).inserted else { continue }
            let content = UNMutableNotificationContent()
            content.title = limit.title
            content.body = threshold == 100 ? localized("limit.exhausted") : localized("limit.used", Format.displayPercent(used))
            if let reset = limit.reset { content.body += " · " + Format.resetLabel(reset, now: Date()) }
            let request = UNNotificationRequest(identifier: limit.key, content: content, trigger: nil)
            Task {
                defer { pending.remove(limit.key) }
                guard enabled else { return }
                let center = UNUserNotificationCenter.current()
                if await center.notificationSettings().authorizationStatus == .denied {
                    enabled = false
                    return
                }
                guard enabled, (limit.reset ?? .distantFuture) > Date() else { return }
                do {
                    try await center.add(request)
                    history.record(threshold, for: limit)
                } catch {
                    NSLog("AI Usage could not schedule a usage notification")
                }
            }
        }
    }
}
