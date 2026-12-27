import AppKit
import SwiftUI
import Combine

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let settings: AppSettings
    private let registry: ProviderRegistry
    private(set) var statusItems: [NSStatusItem] = []
    private var cancellables = Set<AnyCancellable>()
    private weak var openMenu: NSMenu?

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
        // Keep the clicked slot stable while the user interacts with its menu.
        guard openMenu == nil else { return }
        let models = registry.menuBarLayout(settings: settings).items
        // Reuse status bar slots when the order or the most-used service changes.
        while statusItems.count > models.count {
            let item = statusItems.removeLast()
            NSStatusBar.system.removeStatusItem(item)
        }
        while statusItems.count < models.count {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            // Native menu tracking keeps an auto-hidden menu bar visible in full screen.
            let menu = NSMenu()
            menu.delegate = self
            menu.autoenablesItems = false
            menu.showsStateColumn = false
            menu.addItem(NSMenuItem())
            item.menu = menu
            item.button?.imageHugsTitle = true
            item.button?.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            statusItems.append(item)
        }
        for (item, model) in zip(statusItems.reversed(), models) {
            guard let button = item.button else { continue }
            if button.identifier?.rawValue != model.id {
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

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let entry = menu.items.first, entry.view == nil,
              let id = statusItems.first(where: { $0.menu === menu })?.button?.identifier?.rawValue else { return }

        let root = RootPopover(
            selection: ProviderSelection(id),
            settings: settings,
            registry: registry,
            dismissMenu: { [weak menu] in menu?.cancelTracking() }
        ) { [weak entry] height in
            // Resize outside SwiftUI layout, including during AppKit's menu tracking loop.
            RunLoop.main.perform(inModes: [.default, .eventTracking]) {
                entry?.view?.setFrameSize(NSSize(width: 360, height: height))
            }
        }
        let host = StatusMenuView(rootView: root)
        host.sizingOptions = []
        host.setFrameSize(NSSize(width: 360, height: 325))
        entry.view = host
    }

    func menuWillOpen(_ menu: NSMenu) {
        openMenu = menu
    }

    func menuDidClose(_ menu: NSMenu) {
        openMenu = nil
        // AppKit forbids changing menu items inside menuDidClose.
        DispatchQueue.main.async { [weak self, weak menu] in
            guard let self, let menu, self.openMenu !== menu else { return }
            menu.items.first?.view = nil
            self.sync()
        }
    }
}

// AppKit routes keystrokes to the menu's first responder during tracking.
private final class StatusMenuView: NSHostingView<RootPopover> {
    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command,
           let key = event.charactersIgnoringModifiers, rootView.handleMenuShortcut(key) {
            return
        }
        super.keyDown(with: event)
    }
}
