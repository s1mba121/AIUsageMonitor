import SwiftUI
import AppKit

struct RootPopover: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var cursorStore: CursorUsageStore
    @ObservedObject var codexStore: CodexUsageStore

    @ObservedObject private var alerts = UsageAlerts.shared
    @ObservedObject private var updates = Updates.shared

    private let initialTab: SourceTab
    @State private var selectedTab: SourceTab
    @State private var contentHeight: CGFloat = 240
    @State private var maxHeight: CGFloat = 620
    @State private var launchAtLogin = false
    @State private var loginError: String?

    init(
        initialTab: SourceTab,
        settings: AppSettings,
        cursorStore: CursorUsageStore,
        codexStore: CodexUsageStore
    ) {
        self.initialTab = initialTab
        _selectedTab = State(initialValue: initialTab)
        self.settings = settings
        self.cursorStore = cursorStore
        self.codexStore = codexStore
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let loginError { ErrorBanner(text: localized("menu.launchError", loginError)) }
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
            .id(selectedTab)
            footer
        }
        .environment(\.locale, settings.language.locale)
        .frame(width: 360)
        .background(.regularMaterial)
        .onAppear {
            let frame = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }?.visibleFrame
            maxHeight = min(660, max(180, (frame?.height ?? 760) - 128))
            if settings.menuBarMode == .both { selectedTab = initialTab }
            launchAtLogin = LoginItem.isEnabled
            cursorStore.start()
            codexStore.start()
        }
        .onChange(of: settings.menuBarMode) { _, mode in
            if mode == .cursor { selectedTab = .cursor }
            if mode == .codex { selectedTab = .codex }
        }
    }

    @ViewBuilder private var panel: some View {
        switch selectedTab {
        case .cursor:
            if let snapshot = cursorStore.snapshot {
                if let error = cursorStore.errorMessage {
                    ErrorBanner(text: error, retry: refreshActive)
                }
                CursorUsagePanel(snapshot: snapshot, selectedPeriod: $settings.cursorPeriod)
            } else if let error = cursorStore.errorMessage {
                EmptyErrorState(icon: "key.slash", title: localized("cursor.loadError"),
                                message: error, retry: refreshActive)
            } else {
                LoadingState(title: localized("cursor.loading"),
                             subtitle: localized("cursor.loadingHint"))
            }
        case .codex:
            if let snapshot = codexStore.snapshot {
                if let warning = codexStore.warningMessage {
                    ErrorBanner(text: warning, retry: refreshActive)
                }
                CodexUsagePanel(snapshot: snapshot, selectedPeriod: $settings.codexPeriod)
            } else if let error = codexStore.errorMessage {
                EmptyErrorState(icon: "exclamationmark.triangle", title: localized("codex.loadError"),
                                message: error, retry: refreshActive)
            } else {
                LoadingState(title: localized("codex.loading"),
                             subtitle: localized("codex.loadingHint"))
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 3) {
            ForEach(SourceTab.allCases) { tab in
                let selected = selectedTab == tab
                Button { selectedTab = tab } label: {
                    HStack(spacing: 4) {
                        tab.appIcon.accessibilityHidden(true)
                        Text(tab.title).fontWeight(selected ? .semibold : .regular)
                    }
                    .padding(.leading, 5)
                    .padding(.trailing, 10)
                    .frame(height: 32)
                    .contentShape(Rectangle())
                    .background(.primary.opacity(selected ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .keyboardShortcut(tab == .cursor ? "1" : "2")
            }
            Spacer(minLength: 0)
            refreshButton
            settingsMenu.id(settings.language)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var footer: some View {
        let cursor = selectedTab == .cursor
        let date = cursor ? cursorStore.snapshot?.updatedAt : codexStore.snapshot?.updatedAt
        let warning = cursor ? cursorStore.errorMessage : (codexStore.warningMessage ?? codexStore.errorMessage)
        return HStack(spacing: 6) {
            if let date {
                Text(warning == nil ? localized("refresh.updated", Format.time(date)) : localized("refresh.failure"))
                    .monospacedDigit()
                if !cursor, warning == nil, codexStore.snapshot?.limitsAreLive == false {
                    Text(localized("refresh.local"))
                }
            } else {
                Text(activeIsLoading ? localized("refresh.progress") : localized("unavailable"))
            }
            Spacer()
            Link(destination: selectedTab.dashboard) {
                HStack(spacing: 4) {
                    Text(cursor ? localized("menu.cursor") : localized("menu.codex"))
                    Image(systemName: "arrow.up.right").font(.caption)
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
        switch selectedTab {
        case .cursor: return cursorStore.isLoading
        case .codex: return codexStore.isLoading
        }
    }

    private func refreshActive() {
        switch selectedTab {
        case .cursor: cursorStore.refresh()
        case .codex: codexStore.refresh()
        }
    }

    @ViewBuilder
    private var refreshButton: some View {
        if activeIsLoading {
            ProgressView()
                .controlSize(.small)
                .frame(width: 30, height: 30)
        } else {
            Button(action: refreshActive) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("r")
            .accessibilityLabel(localized("refresh"))
            .help(selectedTab == .cursor ? localized("refresh.cursor") : localized("refresh.codex"))
        }
    }

    private var settingsMenu: some View {
        Menu {
            Picker(localized("menu.mode"), selection: $settings.menuBarMode) {
                ForEach(MenuBarMode.allCases) { mode in
                    Label { Text(mode.title) } icon: { mode.menuIcon }.tag(mode)
                }
            }
            Picker(localized("menu.interval"), selection: $settings.refreshInterval) {
                Text(localized("menu.seconds30")).tag(TimeInterval(30))
                Text(localized("menu.minute")).tag(TimeInterval(60))
                Text(localized("menu.minutes5")).tag(TimeInterval(300))
            }
            Picker(localized("language"), selection: $settings.language) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(language.name).tag(language)
                }
            }
            .pickerStyle(.menu)
            Toggle(localized("menu.launch"), isOn: launchBinding)
            Toggle(localized("alerts.toggle"), isOn: Binding(get: { alerts.enabled }, set: alerts.setEnabled))
                .disabled(alerts.requesting)
            Divider()
            Toggle(localized("updates.auto"), isOn: Binding(get: { updates.automatic }, set: updates.setAutomatic))
            Button(localized("updates.check")) { updates.check() }
                .disabled(!updates.canCheck)
            Divider()
            Button(localized("menu.cursor")) {
                NSWorkspace.shared.open(SourceTab.cursor.dashboard)
            }
            Button(localized("menu.codex")) {
                NSWorkspace.shared.open(SourceTab.codex.dashboard)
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

    private var launchBinding: Binding<Bool> {
        Binding(
            get: { launchAtLogin },
            set: { newValue in
                do {
                    try LoginItem.set(newValue)
                    launchAtLogin = newValue
                    loginError = nil
                } catch {
                    launchAtLogin = LoginItem.isEnabled
                    loginError = error.localizedDescription
                }
            }
        )
    }
}
