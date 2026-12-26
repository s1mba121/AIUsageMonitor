import AppKit
import SwiftUI
import Combine

@MainActor
final class MenuBarController: NSObject {
    private let settings: AppSettings
    private let registry: ProviderRegistry
    private var statusItems: [NSStatusItem] = []
    private var cancellables = Set<AnyCancellable>()
    private let presenter = MenuBarPopoverPresenter()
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
        let models = registry.menuBarLayout(settings: settings).items
        // Reuse status bar slots when the order or the most-used service changes.
        while statusItems.count > models.count {
            let item = statusItems.removeLast()
            closePopoverIfAnchored(to: item.button)
            NSStatusBar.system.removeStatusItem(item)
        }
        while statusItems.count < models.count {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.button?.target = self
            item.button?.action = #selector(togglePopover(_:))
            item.button?.imageHugsTitle = true
            item.button?.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            statusItems.append(item)
        }
        for (item, model) in zip(statusItems.reversed(), models) {
            guard let button = item.button else { continue }
            if button.identifier?.rawValue != model.id {
                closePopoverIfAnchored(to: button)
                button.identifier = NSUserInterfaceItemIdentifier(model.id)
            }
            let text = model.text
            let help = model.help
            button.image = model.image
            button.contentTintColor = model.tint
            if let tint = model.tint {
                button.attributedTitle = NSAttributedString(string: text, attributes: [.foregroundColor: tint])
            } else {
                button.title = text
            }
            // AppKit may reset the image position when the title becomes empty.
            button.imagePosition = text.isEmpty ? .imageOnly : .imageLeading
            button.toolTip = help
            button.setAccessibilityLabel(help)
        }
    }

    private func closePopoverIfAnchored(to button: NSStatusBarButton?) {
        guard let activeProviderID, activeProviderID == button?.identifier?.rawValue else { return }
        popover?.close()
        popover = nil
        self.activeProviderID = nil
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
        let root = RootPopover(selection: ProviderSelection(provider.id), settings: settings, registry: registry) { [weak next] height in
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
        presenter.show(next, from: sender)
    }
}