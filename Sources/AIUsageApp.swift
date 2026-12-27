import SwiftUI
import AppKit

@main
struct AIUsageApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var debugWindow: NSWindow?
    private var menuBarController: MenuBarController?

    func applicationWillFinishLaunching(_ notification: Notification) {
        if ProcessInfo.processInfo.environment["AI_USAGE_DEBUG_WINDOW"] == nil {
            UsageAlerts.shared.start()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let registry = ProviderRegistry.shared
        let settings = AppSettings.shared
        NSApp.appearance = settings.theme.appearance
        registry.configure(settings: settings)
        if ProcessInfo.processInfo.environment["AI_USAGE_DEBUG_WINDOW"] == nil {
            WidgetPublisher.shared.start()
            Updates.shared.start()
        }
        registry.start()

        guard ProcessInfo.processInfo.environment["AI_USAGE_DEBUG_WINDOW"] != nil else {
            menuBarController = MenuBarController(settings: settings, registry: registry)
            InstallerCleanup.offerIfInstalled()
            return
        }

        NSApp.setActivationPolicy(.regular)
        let env = ProcessInfo.processInfo.environment
        let requested = env["AI_USAGE_TAB"]?.lowercased()
        let initialID = requested.flatMap { registry.provider($0)?.id } ?? registry.initialProviderID
        let root = RootPopover(
            selection: ProviderSelection(initialID),
            settings: settings,
            registry: registry
        )
        let hosting = NSHostingView(rootView: root)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 360),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "AI Usage"
        hosting.sizingOptions = [.preferredContentSize, .minSize, .maxSize]
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        debugWindow = window
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.contains(WidgetService.settingsURL) {
            AppWindows.shared.navigation.pane = .widgets
            AppWindows.shared.showSettings()
            return
        }
        guard let service = urls.compactMap(WidgetService.init(url:)).first else { return }
        let registry = ProviderRegistry.shared
        if service == .all {
            AppWindows.shared.showUsage()
            registry.refreshAll()
        } else if let provider = registry.provider(service.rawValue) {
            AppWindows.shared.showUsage(providerID: provider.id)
            provider.refresh()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        ProviderRegistry.shared.shutdown()
    }
}
