import AppKit
import UserNotifications

extension AlertEvent {
    func body(for limit: UsageLimit, now: Date) -> String {
        let used = limit.used ?? 0
        var message: String
        switch self {
        case .threshold:
            message = used >= 100 ? localized("limit.exhausted") : localized("limit.used", Format.displayPercent(used))
        case .restored:
            return localized("alerts.restoredBody", Format.displayPercent(100 - used))
        case .beforeReset:
            // Don't truncate the few milliseconds spent handing the reminder to AppKit.
            if let reset = limit.reset, reset.timeIntervalSince(now) >= 60 {
                return localized("reset.minutes", String(Int(ceil(reset.timeIntervalSince(now) / 60))))
            }
            return localized("reset.soon")
        case .unusedWeekly:
            message = localized("alerts.weeklyBody", Format.displayPercent(100 - used))
        case .forecast(let minutes):
            message = localized("alerts.forecastBody", String(minutes))
        }
        if let reset = limit.reset { message += " · " + Format.resetLabel(reset, now: now) }
        return message
    }
}

@MainActor
final class UsageAlerts: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = UsageAlerts()
    private let history = AlertHistory(defaults: .standard)
    private var historyGeneration = 0
    private var pending = Set<String>()
    private var reminder: Timer?
    private var started = false
    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: "usageNotifications") {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "usageNotifications")
            if !enabled { reminder?.invalidate(); reminder = nil }
        }
    }
    @Published var options = AlertOptions.load(from: .standard) {
        didSet {
            guard options != oldValue else { return }
            options.save(to: .standard)
            if enabled && started { evaluate(ProviderRegistry.shared.allAlertLimits) }
        }
    }
    @Published private(set) var requesting = false
    @Published private(set) var testResult: String?

    func start() {
        UNUserNotificationCenter.current().delegate = self
        started = true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification, withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void) {
        var presentation: UNNotificationPresentationOptions = [.banner, .list]
        if notification.request.content.sound != nil { presentation.insert(.sound) }
        completion(presentation)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse, withCompletionHandler completion: @escaping () -> Void) {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { completion(); return }
        let id = response.notification.request.content.userInfo["providerID"] as? String
        Task { @MainActor in
            AppWindows.shared.showUsage(providerID: id)
            completion()
        }
    }

    func setEnabled(_ value: Bool) {
        guard !requesting else { return }
        guard value else { enabled = false; return }
        requestAccess(test: false)
    }

    func clearHistory() {
        historyGeneration += 1
        history.clear()
    }

    func sendTest() { requestAccess(test: true) }

    private func requestAccess(test: Bool) {
        guard !requesting else { return }
        requesting = true
        testResult = nil
        Task {
            defer { requesting = false }
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else {
                enabled = false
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
            if test {
                let provider = ProviderRegistry.shared.providers.first { !options.mutedProviders.contains($0.id) }
                let content = Self.content(title: localized("alerts.testTitle"), body: localized("alerts.testBody"),
                                           providerID: provider?.id, sound: options.sound)
                do {
                    try await center.add(UNNotificationRequest(identifier: "usageTest", content: content, trigger: nil))
                    testResult = "alerts.testSent"
                } catch {
                    testResult = "alerts.testFailed"
                }
            } else {
                enabled = true
                evaluate(ProviderRegistry.shared.allAlertLimits)
            }
        }
    }

    static func content(title: String, body: String, providerID: String?, sound: Bool) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let providerID { content.userInfo = ["providerID": providerID] }
        if sound { content.sound = .default }
        return content
    }

    func evaluate(_ limits: [UsageLimit]) {
        guard enabled, started else { return }
        let now = Date()
        scheduleReminder(now: now)
        for limit in limits {
            let key = limit.key
            let rules = options
            let generation = historyGeneration
            guard !pending.contains(key), let event = history.next(limit, now: now, options: rules) else { continue }
            pending.insert(key)
            Task {
                defer { pending.remove(key) }
                let center = UNUserNotificationCenter.current()
                if await center.notificationSettings().authorizationStatus == .denied {
                    enabled = false
                    return
                }
                let delivery = Date()
                guard enabled, generation == historyGeneration, options == rules, (limit.reset ?? .distantFuture) > delivery,
                      ProviderRegistry.shared.allAlertLimits.contains(where: {
                          $0.key == key && $0.reset == limit.reset && $0.used == limit.used
                      }) else { return }
                let content = Self.content(title: limit.title, body: event.body(for: limit, now: delivery),
                                           providerID: limit.providerID, sound: rules.sound)
                do {
                    try await center.add(UNNotificationRequest(identifier: key, content: content, trigger: nil))
                    guard generation == historyGeneration else { return }
                    history.record(event, for: limit, now: delivery)
                } catch {
                    NSLog("AI Usage could not schedule a usage notification")
                }
            }
        }
    }

    // One wake-up for all services, independent of the regular 30 s to 5 min refresh interval.
    private func scheduleReminder(now: Date) {
        let next = ProviderRegistry.shared.allAlertLimits.compactMap { options.reminderDate(for: $0) }
            .filter { $0 > now }.min()
        guard next != reminder?.fireDate else { return }
        reminder?.invalidate()
        reminder = nil
        guard let next else { return }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.evaluate(ProviderRegistry.shared.allAlertLimits) }
        }
        reminder = timer
        RunLoop.main.add(timer, forMode: .common)
    }
}
