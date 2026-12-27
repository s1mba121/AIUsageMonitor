import Foundation
import Combine
import WidgetKit

@MainActor
final class WidgetPublisher {
    static let shared = WidgetPublisher()
    private var subscription: AnyCancellable?
    private var lastWrite = Date.distantPast
    private var lastReload = Date.distantPast
    private var configuration: AnyCancellable?
    private var delayedReload: Task<Void, Never>?

    func start() {
        guard subscription == nil, let url = WidgetSnapshot.location else { return }
        let registry = ProviderRegistry.shared
        let settings = AppSettings.shared
        subscription = Publishers.Merge(
            registry.objectWillChange.map { _ in () },
            settings.$language.map { _ in () }
        )
        .debounce(for: .seconds(1), scheduler: RunLoop.main)
        .sink { [weak self] in
            self?.publish(registry.widgetSnapshot(language: settings.language, options: settings.widgets),
                          to: url, layoutChanged: false)
        }
        // A privacy change should reach the shared file even if the user immediately quits.
        configuration = settings.$widgets.removeDuplicates().dropFirst().sink { [weak self] options in
            self?.publish(registry.widgetSnapshot(language: settings.language, options: options),
                          to: url, layoutChanged: true)
        }
    }

    private func publish(_ snapshot: WidgetSnapshot, to url: URL, layoutChanged: Bool) {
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
        let firstReading = !(old?.hasReadings ?? false) && snapshot.hasReadings
        // Write each edit immediately, but coalesce reloads while typing a title or using a stepper.
        if layoutChanged, let old, old.templates != snapshot.templates, old.providers == snapshot.providers {
            delayedReload?.cancel()
            delayedReload = Task {
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                reload()
            }
        } else if delay <= 0 || firstReading || old?.language != snapshot.language || layoutChanged {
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
        WidgetCenter.shared.reloadAllTimelines()
    }
}
