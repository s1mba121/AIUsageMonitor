import AppKit
import SwiftUI

@MainActor
final class AppWindows {
    static let shared = AppWindows()
    static let repository = URL(string: "https://github.com/s1mba121/AIUsageMonitor")!

    private let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    let navigation = SettingsNavigation()
    private(set) lazy var preferences = makeWindow(
        SettingsView(navigation: navigation, bundle: bundle), title: "menu.settings", resizable: true
    )

    private lazy var usageSelection = ProviderSelection(Self.initialProviderID())
    private lazy var usage = makeWindow(
        RootPopover(selection: usageSelection, settings: .shared, registry: .shared),
        title: "AI Usage"
    )

    private static func initialProviderID() -> String {
        ProviderRegistry.shared.menuBarLayout(settings: .shared).items.first?.id
            ?? ProviderRegistry.shared.initialProviderID
    }

    func showUsage(providerID: String? = nil) {
        if let providerID, ProviderRegistry.shared.provider(providerID) != nil {
            usageSelection.id = providerID
        }
        present(usage)
    }
    func showSettings() { present(preferences) }
    func showAbout() {
        navigation.pane = .about
        showSettings()
    }

    private func present(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow<Content: View>(_ view: Content, title: String, resizable: Bool = false) -> NSWindow {
        let window = AppWindow(contentRect: .zero, styleMask: [.titled, .closable],
                               backing: .buffered, defer: false)
        if resizable { window.styleMask.insert(.resizable) }
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.title = localized(title)
        let host = NSHostingView(rootView: WindowContent(content: view) { [weak window] in
            window?.title = localized(title)
        })
        window.contentView = host
        if resizable {
            window.setContentSize(NSSize(width: 808, height: 590))
        } else {
            window.setContentSize(host.fittingSize)
        }
        window.center()
        if resizable { window.setFrameAutosaveName("AIUsageSettings") }
        return window
    }
}

private final class AppWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "w": performClose(nil)
            case ",": AppWindows.shared.showSettings()
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private struct WindowContent<Content: View>: View {
    @ObservedObject private var settings = AppSettings.shared
    let content: Content
    let refreshTitle: () -> Void

    init(content: Content, refreshTitle: @escaping () -> Void) {
        self.content = content
        self.refreshTitle = refreshTitle
    }

    var body: some View {
        content
            .environment(\.locale, settings.language.locale)
            .onChange(of: settings.language) { refreshTitle() }
    }
}

struct AboutView: View {
    @ObservedObject private var settings = AppSettings.shared
    private let version: String
    private let build: String
    private let icon: NSImage
    private let bundle: Bundle
    @State private var showLicenses = false

    init(bundle: Bundle) {
        self.bundle = bundle
        version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        icon = bundle.url(forResource: "AppIcon", withExtension: "icns")
            .flatMap(NSImage.init(contentsOf:)) ?? NSApp.applicationIconImage
    }

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("AI Usage").font(.title.bold()).padding(.top, 6)
            Text(localized("about.version", version, build))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(.top, 4)
            Link(destination: AppWindows.repository) {
                HStack(spacing: 4) {
                    Text(localized("about.github"))
                    Image(systemName: "arrow.up.right").font(.caption)
                }
            }
            .padding(.top, 18)
            Button(localized("about.licenses")) { showLicenses = true }
                .padding(.top, 12)
                .sheet(isPresented: $showLicenses) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(localized("about.licenses")).font(.title2.bold())
                        license("AI Usage  ·  © 2026 s1mba121", "NOTICE")
                        license("GNU GPL  ·  GPL-3.0-or-later", "AI-Usage-LICENSE")
                        license("Sparkle  2.11.0", "Sparkle-LICENSE")
                        license("Lobe Icons  ·  MIT", "LobeIcons-LICENSE")
                        HStack {
                            Spacer()
                            Button("OK") { showLicenses = false }.keyboardShortcut(.defaultAction)
                        }
                    }
                    .frame(width: 350)
                    .padding(22)
                }
        }
        .frame(width: 320)
        .padding(.vertical, 24)
        .background(Color(nsColor: .windowBackgroundColor))
        .id(settings.language)
    }

    private func license(_ title: String, _ file: String) -> some View {
        let url = bundle.url(forResource: file, withExtension: "txt")
        return Button {
            if let url { NSWorkspace.shared.open(url) }
        } label: {
            Label(title, systemImage: "doc.text")
        }
        .buttonStyle(.link)
        .disabled(url == nil)
    }
}
