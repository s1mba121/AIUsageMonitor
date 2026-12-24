import SwiftUI
import AppKit

struct RootPopover: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var registry: ProviderRegistry

    private let initialProviderID: String
    @State private var selectedProviderID: String
    @State private var contentHeight: CGFloat = 240
    @State private var maxHeight: CGFloat = 620

    init(
        initialProviderID: String,
        settings: AppSettings,
        registry: ProviderRegistry
    ) {
        self.initialProviderID = initialProviderID
        _selectedProviderID = State(initialValue: initialProviderID)
        self.settings = settings
        self.registry = registry
    }

    private var selectedProvider: (any UsageProvider)? {
        registry.provider(selectedProviderID) ?? registry.providers.first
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
            .frame(height: min(contentHeight, maxHeight))
            .id(selectedProviderID)
            footer
        }
        .environment(\.locale, settings.language.locale)
        .frame(width: 360)
        .background(.regularMaterial)
        .onAppear {
            let frame = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }?.visibleFrame
            maxHeight = min(660, max(180, (frame?.height ?? 760) - 128))
            if registry.provider(selectedProviderID) == nil {
                selectedProviderID = registry.initialProviderID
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
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 3) {
                        ForEach(registry.providers.indices, id: \.self) { index in
                            let provider = registry.providers[index]
                            let selected = selectedProviderID == provider.id
                            Button { selectedProviderID = provider.id } label: {
                                HStack(spacing: 4) {
                                    ProviderIcons.appIcon(for: provider.descriptor, size: 20)
                                        .accessibilityHidden(true)
                                    Text(provider.descriptor.title)
                                        .fontWeight(selected ? .semibold : .regular)
                                        .lineLimit(1)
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
                            .id(provider.id)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onAppear {
                    proxy.scrollTo(selectedProviderID, anchor: .center)
                }
                .onChange(of: selectedProviderID) { _, id in
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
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

    private var settingsMenu: some View {
        Menu {
            Button(localized("menu.settings") + "…") { AppWindows.shared.showSettings() }
                .keyboardShortcut(",")
            Button(localized("menu.about")) { AppWindows.shared.showAbout() }
            Divider()
            ForEach(registry.providers.indices, id: \.self) { index in
                let provider = registry.providers[index]
                Button(provider.descriptor.dashboardTitle) {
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
