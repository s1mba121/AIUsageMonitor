import Foundation
import Combine
import WidgetKit

@MainActor
final class WidgetPublisher {
    static let shared = WidgetPublisher()
    private var subscription: AnyCancellable?
    private var lastWrite = Date.distantPast
    private var lastReload = Date.distantPast
    private var delayedReload: Task<Void, Never>?

    func start() {
        guard subscription == nil, let url = WidgetSnapshot.location else { return }
        subscription = Publishers.CombineLatest3(CursorUsageStore.shared.$snapshot,
                                                  CodexUsageStore.shared.$snapshot,
                                                  AppSettings.shared.$language)
            .debounce(for: .seconds(1), scheduler: RunLoop.main)
            .sink { [weak self] cursor, codex, language in
                func window(_ value: CodexRateWindow?) -> WidgetSnapshot.Limit? {
                    guard let value, let observed = codex?.limitsObservedAt else { return nil }
                    return .init(value.usedPercent, reset: value.resetsAt, observed: observed)
                }
                let data = WidgetSnapshot(
                    language: language.rawValue,
                    cursor: cursor.flatMap { .init($0.percent, reset: $0.resetAt, observed: $0.updatedAt) },
                    fiveHours: window(codex?.rateLimits?.primary),
                    week: window(codex?.rateLimits?.secondary)
                )
                self?.publish(data, to: url)
            }
    }

    private func publish(_ snapshot: WidgetSnapshot, to url: URL) {
        let now = Date()
        let old = WidgetSnapshot.read(from: url)
        let changed = old.map { snapshot.needsReload(comparedTo: $0, now: now) } ?? true
        guard changed || now.timeIntervalSince(lastWrite) >= 300 else { return }
        do {
            try snapshot.write(to: url)
            lastWrite = now
        } catch {
            NSLog("AI Usage could not update the widget snapshot")
            return
        }
        guard changed else { return }
        let delay = 300 - now.timeIntervalSince(lastReload)
        // The two providers can finish their first refresh several seconds apart.
        let firstReading = (old?.cursor == nil && snapshot.cursor != nil)
            || (old?.fiveHours == nil && snapshot.fiveHours != nil)
            || (old?.week == nil && snapshot.week != nil)
        if delay <= 0 || firstReading || old?.language != snapshot.language {
            reload()
        } else if delayedReload == nil {
            delayedReload = Task {
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                reload()
            }
        }
    }

    private func reload() {
        delayedReload?.cancel()
        delayedReload = nil
        lastReload = Date()
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshot.kind)
    }
}
