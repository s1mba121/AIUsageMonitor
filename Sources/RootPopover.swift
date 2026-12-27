import SwiftUI
import AppKit

final class ProviderSelection: ObservableObject {
    @Published var id: String
    init(_ id: String) { self.id = id }
}

struct RootPopover: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var registry: ProviderRegistry

    private let dismissMenu: (() -> Void)?
    private let onHeightChange: ((CGFloat) -> Void)?
    @ObservedObject private var selection: ProviderSelection
    @State private var contentHeight: CGFloat = 240
    @State private var maxHeight: CGFloat = 620

    init(
        selection: ProviderSelection,
        settings: AppSettings,
        registry: ProviderRegistry,
        dismissMenu: (() -> Void)? = nil,
        onHeightChange: ((CGFloat) -> Void)? = nil
    ) {
        self.selection = selection
        self.settings = settings
        self.registry = registry
        self.dismissMenu = dismissMenu
        self.onHeightChange = onHeightChange
    }

    private var scrollHeight: CGFloat { min(contentHeight, maxHeight) }

    // Top bar (48) + divider (1) + footer (36).
    private var totalHeight: CGFloat { scrollHeight + 85 }

    private var selectedProvider: (any UsageProvider)? {
        registry.provider(selection.id) ?? registry.providers.first
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    panel.id(settings.language)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    contentHeight = $0.rounded(.up)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(minHeight: 0, idealHeight: scrollHeight, maxHeight: scrollHeight)
            .id(selection.id)
            footer
        }
        .environment(\.locale, settings.language.locale)
        .frame(width: 360)
        .background {
            if dismissMenu == nil { Rectangle().fill(.regularMaterial) }
        }
        .onChange(of: totalHeight, initial: true) { _, height in
            onHeightChange?(height)
        }
        .onAppear {
            let frame = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }?.visibleFrame
            // Leave room for the header, footer and system menu margins.
            maxHeight = min(580, max(180, (frame?.height ?? 760) - 128))
            if registry.provider(selection.id) == nil {
                selection.id = registry.initialProviderID
            }
            registry.start()
        }
    }

    @ViewBuilder private var panel: some View {
        if let provider = selectedProvider {
            if provider.hasContent {
                if let warning = provider.warningMessage {
                    ErrorBanner(text: warning, retry: refreshActive)
                }
                provider.makeContent()
            } else if let error = provider.errorMessage {
                EmptyErrorState(icon: provider.errorIcon, title: provider.errorTitle,
                                message: error, retry: refreshActive)
            } else {
                LoadingState(title: provider.loadingTitle,
                             subtitle: provider.loadingHint)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 2) {
            HStack(spacing: 3) {
                ForEach(registry.providers.indices, id: \.self) { index in
                    let provider = registry.providers[index]
                    let selected = selection.id == provider.id
                    Button { selection.id = provider.id } label: {
                        HStack(spacing: 4) {
                            ProviderIcons.appIcon(for: provider.descriptor, size: 20)
                                .accessibilityHidden(true)
                            Text(provider.descriptor.title)
                                .fontWeight(selected ? .semibold : .regular)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .padding(.leading, 4)
                        .padding(.trailing, 8)
                        .frame(height: 32)
                        .contentShape(Rectangle())
                        .background(.primary.opacity(selected ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .modifier(ProviderTabShortcut(index: index))
                }
            }
            Spacer(minLength: 0)
            refreshButton
            settingsMenu.id(settings.language)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
    }

    private var footer: some View {
        let provider = selectedProvider
        let date = provider?.updatedAt
        let warning = provider?.warningMessage
        return HStack(spacing: 6) {
            if let date {
                Text(warning == nil ? localized("refresh.updated", Format.time(date)) : localized("refresh.failure"))
                    .monospacedDigit()
                if warning == nil, let note = provider?.statusNote {
                    Text(note)
                }
            } else {
                Text((provider?.isLoading ?? false) ? localized("refresh.progress") : localized("unavailable"))
            }
            Spacer()
            if let provider {
                Link(destination: provider.descriptor.dashboard) {
                    HStack(spacing: 4) {
                        Text(provider.descriptor.dashboardTitle)
                        Image(systemName: "arrow.up.right").font(.caption)
                    }
                }
                .environment(\.openURL, OpenURLAction { _ in
                    dismissMenu?()
                    return .systemAction
                })
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 18)
        .frame(height: 36)
        .overlay(alignment: .top) { Divider() }
    }

    private var activeIsLoading: Bool {
        selectedProvider?.isLoading ?? false
    }

    private func refreshActive() {
        selectedProvider?.refresh()
    }

    @ViewBuilder
    private var refreshButton: some View {
        if activeIsLoading {
            ProgressView()
                .controlSize(.small)
                .frame(width: 30, height: 30)
        } else if let provider = selectedProvider {
            Button(action: refreshActive) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("r")
            .accessibilityLabel(localized("refresh"))
            .help(provider.refreshHelp)
        }
    }

    private func showSettings() {
        dismissMenu?()
        AppWindows.shared.showSettings()
    }

    func handleMenuShortcut(_ key: String) -> Bool {
        switch key {
        case ",":
            showSettings()
        case "r":
            if !activeIsLoading { refreshActive() }
        default:
            guard let number = Int(key), (1...9).contains(number),
                  number <= registry.providers.count else { return false }
            selection.id = registry.providers[number - 1].id
        }
        return true
    }

    private var settingsMenu: some View {
        Menu {
            Button(localized("menu.settings") + "…") {
                showSettings()
            }
            .keyboardShortcut(",")
            Button(localized("menu.about")) {
                dismissMenu?()
                AppWindows.shared.showAbout()
            }
            Divider()
            ForEach(registry.providers.indices, id: \.self) { index in
                let provider = registry.providers[index]
                Button(provider.descriptor.dashboardTitle) {
                    dismissMenu?()
                    NSWorkspace.shared.open(provider.descriptor.dashboard)
                }
            }
            Divider()
            Button(localized("menu.quit")) {
                NSApp.terminate(nil)
            }
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 30)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(localized("menu.settingsHelp"))
        .accessibilityLabel(localized("menu.settings"))
    }
}

private struct ProviderTabShortcut: ViewModifier {
    let index: Int

    @ViewBuilder
    func body(content: Content) -> some View {
        if index < 9 {
            content.keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
        } else {
            content
        }
    }
}