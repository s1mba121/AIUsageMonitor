import SwiftUI
import AppKit

struct RootPopover: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var cursorStore: CursorUsageStore
    @ObservedObject var codexStore: CodexUsageStore

    @State private var selectedTab: SourceTab
    @State private var launchAtLogin = false
    @State private var loginError: String?

    init(
        initialTab: SourceTab,
        settings: AppSettings,
        cursorStore: CursorUsageStore,
        codexStore: CodexUsageStore
    ) {
        _selectedTab = State(initialValue: initialTab)
        self.settings = settings
        self.cursorStore = cursorStore
        self.codexStore = codexStore
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar

            if let loginError {
                ErrorBanner(text: loginError)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }

            switch selectedTab {
            case .cursor:
                CursorUsagePanel(store: cursorStore)
            case .codex:
                CodexUsagePanel(store: codexStore)
            }
        }
        .frame(width: 384)
        .background(PopoverBackground())
        .onAppear {
            launchAtLogin = LoginItem.isEnabled
            cursorStore.start()
            codexStore.start()
        }
        .onChange(of: settings.menuBarMode) { _, newMode in
            switch newMode {
            case .cursor:
                if selectedTab != .cursor { selectedTab = .cursor }
            case .codex:
                if selectedTab != .codex { selectedTab = .codex }
            case .both:
                break
            }
        }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            tabSwitcher
            Spacer(minLength: 0)
            refreshButton
            settingsMenu
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var tabSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(SourceTab.allCases) { tab in
                let selected = selectedTab == tab
                Button {
                    guard selectedTab != tab else { return }
                    withAnimation(.easeOut(duration: 0.15)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .foregroundStyle(selected ? Color.white : Color.secondary)
                    .background {
                        if selected {
                            Capsule().fill(tab.gradient)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(tab == .cursor ? "Показать Cursor" : "Показать Codex")
            }
        }
        .padding(2)
        .background(Color.primary.opacity(0.06), in: Capsule())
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
                .frame(width: 20, height: 20)
        } else {
            Button(action: refreshActive) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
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
                NSWorkspace.shared.open(URL(string: "https://cursor.com/dashboard")!)
            }
            Button("Лимиты ChatGPT") {
                NSWorkspace.shared.open(URL(string: "https://chatgpt.com/settings/usage")!)
            }
            Divider()
            Button("Выход") {
                NSApp.terminate(nil)
            }
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 20, height: 20)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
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
