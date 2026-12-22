import AppKit
import Combine
#if !PREVIEWS
import Sparkle
#endif

@MainActor
final class Updates: ObservableObject {
    static let shared = Updates()

    #if !PREVIEWS
    private let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    private var subscription: AnyCancellable?
    #endif

    @Published private(set) var automatic = false
    @Published private(set) var canCheck = false

    func start() {
        #if !PREVIEWS
        controller.startUpdater()
        let updater = controller.updater
        updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
        subscription = updater.publisher(for: \.automaticallyChecksForUpdates)
            .combineLatest(updater.publisher(for: \.automaticallyDownloadsUpdates))
            .sink { [weak self] checks, downloads in self?.automatic = checks && downloads }
        #endif
    }

    func setAutomatic(_ enabled: Bool) {
        #if !PREVIEWS
        controller.updater.automaticallyChecksForUpdates = enabled
        controller.updater.automaticallyDownloadsUpdates = enabled
        #endif
    }

    func check() {
        #if !PREVIEWS
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
        #endif
    }
}
