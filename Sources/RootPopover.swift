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
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let loginError { ErrorBanner(text: loginError) }
                    panel
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    contentHeight = $0.rounded(.up)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(contentHeight, maxHeight))
            .id(selectedTab)
            footer
        }
        .frame(width: 404)
        .background(Color(nsColor: .windowBackgroundColor))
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
        HStack(spacing: 6) {
            AppIcon().frame(width: 30, height: 30).help("AI Usage")
            HStack(spacing: 2) {
                ForEach(SourceTab.allCases) { tab in
                    let selected = selectedTab == tab
                    Button { selectedTab = tab } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.icon)
                                .foregroundStyle(selected ? tab.accent : Color.secondary)
                            Text(tab.title)
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 98, height: 28)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor))
                                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .keyboardShortcut(tab == .cursor ? "1" : "2")
                }
            }
            .padding(3)
            .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .padding(.leading, 6)
            Spacer(minLength: 0)
            refreshButton
            settingsMenu
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var footer: some View {
        let cursor = selectedTab == .cursor
        let date = cursor ? cursorStore.snapshot?.updatedAt : codexStore.snapshot?.updatedAt
        let warning = cursor ? cursorStore.errorMessage : (codexStore.warningMessage ?? codexStore.errorMessage)
        return HStack(spacing: 6) {
            Circle().fill(warning != nil ? Color.orange : (activeIsLoading ? .secondary : .green))
                .frame(width: 7, height: 7)
            if let date {
                Text(warning == nil ? "Обновлено \(Format.timeFormatter.string(from: date))" : "Сбой обновления")
                    .monospacedDigit()
                if !cursor, warning == nil, let snapshot = codexStore.snapshot {
                    Text(snapshot.limitsAreLive ? "· API" : "· локально")
                }
            } else {
                Text(activeIsLoading ? "Обновление…" : "Нет данных")
            }
            Spacer()
            Link(destination: selectedTab.dashboard) {
                HStack(spacing: 4) {
                    Text(cursor ? "Дашборд Cursor" : "Лимиты ChatGPT")
                    Image(systemName: "arrow.up.right").font(.caption)
                }
            }
        }
        .font(.system(size: 12))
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
                    Label(mode.title, systemImage: mode.icon).tag(mode)
                }
            }
            Picker("Обновление", selection: $settings.refreshInterval) {
                Text("30 секунд").tag(TimeInterval(30))
                Text("1 минута").tag(TimeInterval(60))
                Text("5 минут").tag(TimeInterval(300))
            }
            Toggle("Запускать при входе", isOn: launchBinding)
            Divider()
            Button("Дашборд Cursor") {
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
