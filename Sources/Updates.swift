import AppKit
import Combine
#if !PREVIEWS
import Sparkle
#endif

@MainActor
final class Updates: NSObject, ObservableObject {
    static let shared = Updates()

    #if !PREVIEWS
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil
    )
    private var subscription: AnyCancellable?
    private var presentedVersion: String?
    #endif

    @Published private(set) var automatic = false

    func start() {
        #if !PREVIEWS
        guard subscription == nil else { return }
        controller.startUpdater()
        let updater = controller.updater
        if updater.automaticallyChecksForUpdates {
            updater.checkForUpdatesInBackground()
        }
        subscription = updater.publisher(for: \.automaticallyChecksForUpdates)
            .combineLatest(updater.publisher(for: \.automaticallyDownloadsUpdates))
            .sink { [weak self] checks, downloads in self?.automatic = checks && downloads }
        #endif
    }

    func checkNow() {
        #if !PREVIEWS
        controller.checkForUpdates(nil)
        #endif
    }

    func setAutomatic(_ enabled: Bool) {
        #if !PREVIEWS
        controller.updater.automaticallyChecksForUpdates = enabled
        controller.updater.automaticallyDownloadsUpdates = enabled
        #endif
    }
}

#if !PREVIEWS
extension Updates: SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        guard !item.isCriticalUpdate, item.versionString != presentedVersion,
              updater.automaticallyChecksForUpdates, updater.automaticallyDownloadsUpdates else { return false }
        presentedVersion = item.versionString
        let alert = NSAlert()
        alert.messageText = localized("updates.ready", item.displayVersionString)
        alert.informativeText = localized("updates.detail")
        alert.addButton(withTitle: localized("updates.restart"))
        alert.addButton(withTitle: localized("updates.quit")).keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return false }
        // Sparkle transfers control to the delegate only after it returns true.
        DispatchQueue.main.async { install() }
        return true
    }
}
#endif
