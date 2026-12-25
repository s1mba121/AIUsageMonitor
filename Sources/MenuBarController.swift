import AppKit
import SwiftUI
import Combine

@MainActor
final class MenuBarController: NSObject {
    private let settings: AppSettings
    private let registry: ProviderRegistry
    private var statusItems: [String: NSStatusItem] = [:]
    private var cancellables = Set<AnyCancellable>()
    private var popover: NSPopover?
    private var activeProviderID: String?

    init(settings: AppSettings, registry: ProviderRegistry) {
        self.settings = settings
        self.registry = registry
        super.init()
        settings.objectWillChange
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        registry.objectWillChange
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        sync()
    }

    private func scheduleSync() {
        Task { @MainActor [weak self] in self?.sync() }
    }

    private func sync() {
        let visible = registry.providers.filter { settings.showsProvider($0.id) }
        let visibleIDs = Set(visible.map(\.id))

        for (id, item) in statusItems where !visibleIDs.contains(id) {
            NSStatusBar.system.removeStatusItem(item)
            statusItems[id] = nil
            if activeProviderID == id {
                popover?.close()
                popover = nil
                activeProviderID = nil
            }
        }

        for provider in visible {
            let item: NSStatusItem
            if let existing = statusItems[provider.id] {
                item = existing
            } else {
                item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.button?.target = self
                item.button?.action = #selector(togglePopover(_:))
                item.button?.imagePosition = .imageLeading
                item.button?.imageHugsTitle = true
                statusItems[provider.id] = item
            }
            guard let button = item.button else { continue }
            let model = provider.menuBar(remaining: settings.showRemaining)
            button.identifier = NSUserInterfaceItemIdentifier(provider.id)
            button.image = ProviderIcons.menuNSImage(for: provider.descriptor)
            button.image?.isTemplate = true
            button.title = model.text
            button.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.toolTip = model.help
            button.setAccessibilityLabel(model.help)
        }
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        guard let id = sender.identifier?.rawValue, let provider = registry.provider(id) else { return }
        if popover?.isShown == true, activeProviderID == id {
            popover?.close()
            return
        }
        popover?.close()
        let next = NSPopover()
        next.behavior = .transient
        next.animates = true
        next.contentSize = NSSize(width: 360, height: 420)
        let root = RootPopover(initialProviderID: provider.id, settings: settings, registry: registry) { [weak next] height in
            // Deferred so AppKit is not resized in the middle of a SwiftUI layout pass.
            DispatchQueue.main.async {
                next?.contentSize = NSSize(width: 360, height: min(700, height))
            }
        }
        let host = NSHostingController(rootView: root)
        // The popover size is set only by the callback above.
        host.sizingOptions = []
        next.contentViewController = host
        popover = next
        activeProviderID = id
        next.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
    }
}