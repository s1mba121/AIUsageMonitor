import Foundation
import AppKit
import SwiftUI

@MainActor
func checkMenuBar() {
    let registry = ProviderRegistry.shared
    func service(_ id: String, _ values: [Double?]) -> MenuBarService {
        let provider = registry.provider(id)!
        let limits = provider.menuBarLimits(at: Date())
        precondition(values.count == limits.count)
        return MenuBarService(descriptor: provider.descriptor, limits: zip(limits, values).map {
            MenuBarLimit(kind: $0.kind, title: $0.title, used: $1)
        })
    }

    var services = [service("cursor", [42.6]), service("codex", [64, 80]), service("claude", [31, 90, 99])]
    var options = MenuBarOptions()
    func layout(hidden: Set<String> = [], remaining: Bool = false) -> MenuBarLayout {
        MenuBarLayout(services: services, hidden: hidden, options: options, remaining: remaining)
    }

    precondition(layout().items.map(\.text) == [Format.percent(42.6), "64% · 80%", "31% · 90%"])
    precondition(layout().items.allSatisfy { $0.tint == nil })
    precondition(layout(remaining: true).items[1].text == "36% · 20%")
    precondition(layout().moving("cursor", to: "claude") == ["codex", "claude", "cursor"])
    precondition(layout().moving("other", to: "cursor") == nil)
    options.order = ["removed", "codex", "codex"]
    options.colors = true
    let ordered = layout().items
    precondition(ordered.map(\.id) == ["codex", "cursor", "claude"])
    precondition(ordered.map(\.tint) == [.systemOrange, nil, .systemRed])
    precondition(layout(hidden: Set(services.map(\.id))).items.count == 1)

    options.mode = .compact
    precondition(layout().items.map(\.text) == ["64%", "43%", "31%"])
    precondition(layout().items[0].tint == nil)
    options.limits["codex"] = [.week]
    precondition(layout().items[0].text == localized("menu.week", "80%"))
    options.mode = .single
    options.singleID = "claude"
    precondition(layout().items.map(\.id) == ["claude"])
    precondition(layout(hidden: ["claude"]).items.map(\.id) == ["codex"])
    options.mode = .icons
    precondition(layout().items.allSatisfy { $0.text.isEmpty && !$0.help.isEmpty })
    options.mode = .critical
    precondition(layout().items.map(\.id) == ["claude"])
    precondition(layout(remaining: true).items[0].text == localized("menu.week", "10%"))
    precondition(layout(remaining: true).items[0].tint == .systemRed)
    precondition(layout(hidden: ["claude"]).items[0].id == "codex")
    options.limits["claude"] = [.fiveHour, .spend]
    precondition(layout().items[0].text == "$99%")
    options.limits["claude"] = [.fiveHour]
    precondition(layout().items[0].id == "codex")
    options.limits = [:]
    services = [service("codex", [nil, 80]), service("claude", [80, nil, nil])]
    precondition(layout().items[0].id == "codex")
    options.mode = .compact
    precondition(layout().items[0].text == localized("menu.week", "80%"))
    services = [service("codex", [nil, nil]), service("cursor", [nil])]
    options.mode = .critical
    precondition(layout().items.map(\.text) == ["—"])
    precondition(layout().items[0].tint == nil)
    services = []
    precondition(layout().items.isEmpty)
}

@MainActor
func renderMenuSettings(_ language: AppLanguage) throws {
    let settings = AppSettings.shared
    let original = settings.menuBar
    defer { settings.menuBar = original }
    let navigation = SettingsNavigation(.menuBar)
    let bundle = Bundle(url: URL(fileURLWithPath: "build/Preview.app"))!
    let view = SettingsView(navigation: navigation, bundle: bundle).environment(\.locale, language.locale)
    let host = NSHostingView(rootView: view)
    let window = NSWindow(contentRect: .zero, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.contentView = host
    window.setContentSize(NSSize(width: 808, height: 590))
    for (theme, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
        window.appearance = NSAppearance(named: appearance)
        settings.menuBar = MenuBarOptions(mode: theme == "light" ? .standard : .single,
                                          order: ["codex", "claude", "cursor"], singleID: "codex",
                                          rings: true, colors: true)
        for (pane, name) in [(SettingsPane.menuBar, "menu-settings"), (.services, "services-demo"), (.widgets, "widgets-demo")] {
            navigation.pane = pane
            RunLoop.main.run(until: Date().addingTimeInterval(0.35))
            host.layoutSubtreeIfNeeded()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let file = "build/\(language.rawValue)-\(name)-\(theme).png"
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
        }
    }
}

@MainActor
func checkRefreshSchedule() {
    let settings = AppSettings.shared
    let original = settings.hiddenProviderIDs
    defer { settings.hiddenProviderIDs = original }
    let cursor = PreviewCursorProvider()
    let codex = PreviewCodexProvider()
    let registry = ProviderRegistry(providers: [cursor, codex])
    let workspace = NotificationCenter()
    func wake() {
        workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
    settings.hiddenProviderIDs = ["cursor"]
    registry.configure(settings: settings, workspace: workspace)
    registry.start()
    registry.start()
    precondition(cursor.refreshCount == 0 && codex.refreshCount == 1)
    registry.refreshAll()
    wake()
    precondition(cursor.refreshCount == 0 && codex.refreshCount == 3)
    settings.setShowsProvider("cursor", true)
    precondition(cursor.refreshCount == 1 && codex.refreshCount == 3)
    settings.setShowsProvider("codex", false)
    cursor.isLoading = true
    wake()
    precondition(cursor.refreshCount == 1 && codex.refreshCount == 3)
    cursor.isLoading = false
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    precondition(cursor.refreshCount == 2)
    codex.refresh()
    registry.shutdown()
    wake()
    precondition(cursor.refreshCount == 2 && codex.refreshCount == 4)
    print("Passed refresh visibility, resume, wake and shutdown checks")
}
