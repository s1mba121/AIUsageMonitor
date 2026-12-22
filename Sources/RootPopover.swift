import SwiftUI
import AppKit

struct RootPopover: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var cursorStore: CursorUsageStore
    @ObservedObject var codexStore: CodexUsageStore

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
                    if let loginError { ErrorBanner(text: loginError) }
                    panel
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
                EmptyErrorState(icon: "key.slash", title: "Не удалось получить данные Cursor",
                                message: error, retry: refreshActive)
            } else {
                LoadingState(title: "Загружаем данные Cursor…",
                             subtitle: "При первом запуске macOS может запросить доступ к связке ключей.")
            }
        case .codex:
            if let snapshot = codexStore.snapshot {
                if let warning = codexStore.warningMessage {
                    ErrorBanner(text: warning, retry: refreshActive)
                }
                CodexUsagePanel(snapshot: snapshot, selectedPeriod: $settings.codexPeriod)
            } else if let error = codexStore.errorMessage {
                EmptyErrorState(icon: "exclamationmark.triangle", title: "Не удалось получить данные Codex",
                                message: error, retry: refreshActive)
            } else {
                LoadingState(title: "Загружаем данные Codex…",
                             subtitle: "Считаем токены в локальных сессиях и проверяем лимиты.")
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
            settingsMenu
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
                Text(warning == nil ? "Обновлено \(Format.timeFormatter.string(from: date))" : "Сбой обновления")
                    .monospacedDigit()
                if !cursor, warning == nil, codexStore.snapshot?.limitsAreLive == false {
                    Text("· локально")
                }
            } else {
                Text(activeIsLoading ? "Обновление…" : "Нет данных")
            }
            Spacer()
            Link(destination: selectedTab.dashboard) {
                HStack(spacing: 4) {
                    Text(cursor ? "Кабинет Cursor" : "Лимиты ChatGPT")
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
            .accessibilityLabel("Обновить")
            .help(selectedTab == .cursor ? "Обновить Cursor" : "Обновить Codex")
        }
    }

    private var settingsMenu: some View {
        Menu {
            Picker("В строке меню", selection: $settings.menuBarMode) {
                ForEach(MenuBarMode.allCases) { mode in
                    Label { Text(mode.title) } icon: { mode.menuIcon }.tag(mode)
                }
            }
            Picker("Обновление", selection: $settings.refreshInterval) {
                Text("30 секунд").tag(TimeInterval(30))
                Text("1 минута").tag(TimeInterval(60))
                Text("5 минут").tag(TimeInterval(300))
            }
            Toggle("Запускать при входе", isOn: launchBinding)
            Divider()
            Button("Кабинет Cursor") {
                NSWorkspace.shared.open(SourceTab.cursor.dashboard)
            }
            Button("Лимиты ChatGPT") {
                NSWorkspace.shared.open(SourceTab.codex.dashboard)
            }
            Divider()
            Button("Выход") {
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
        .help("Настройки AI Usage")
        .accessibilityLabel("Настройки")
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
                    loginError = "Автозапуск: \(error.localizedDescription)"
                }
            }
        )
    }
}
