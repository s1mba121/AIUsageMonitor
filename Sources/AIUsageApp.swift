import SwiftUI
import AppKit

@main
struct AIUsageApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var settings = AppSettings.shared
    @StateObject private var cursorStore = CursorUsageStore.shared
    @StateObject private var codexStore = CodexUsageStore.shared

    var body: some Scene {
        // Отдельный индикатор Cursor в строке меню.
        MenuBarExtra(isInserted: cursorInserted) {
            RootPopover(
                initialTab: .cursor,
                settings: settings,
                cursorStore: cursorStore,
                codexStore: codexStore
            )
        } label: {
            CursorMenuBarLabel(store: cursorStore)
        }
        .menuBarExtraStyle(.window)

        // Отдельный индикатор Codex в строке меню.
        MenuBarExtra(isInserted: codexInserted) {
            RootPopover(
                initialTab: .codex,
                settings: settings,
                cursorStore: cursorStore,
                codexStore: codexStore
            )
        } label: {
            CodexMenuBarLabel(store: codexStore)
        }
        .menuBarExtraStyle(.window)
    }

    private var cursorInserted: Binding<Bool> {
        Binding(
            get: { settings.menuBarMode.showsCursor },
            set: { isOn in
                guard !isOn else { return }
                let newMode = settings.menuBarMode.modeAfterHiding(.cursor)
                guard newMode != settings.menuBarMode else { return }
                settings.menuBarMode = newMode
            }
        )
    }

    private var codexInserted: Binding<Bool> {
        Binding(
            get: { settings.menuBarMode.showsCodex },
            set: { isOn in
                guard !isOn else { return }
                let newMode = settings.menuBarMode.modeAfterHiding(.codex)
                guard newMode != settings.menuBarMode else { return }
                settings.menuBarMode = newMode
            }
        )
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var debugWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppSettings.shared.syncStores()
        CursorUsageStore.shared.start()
        CodexUsageStore.shared.start()

        guard ProcessInfo.processInfo.environment["AI_USAGE_DEBUG_WINDOW"] != nil else {
            return
        }

        NSApp.setActivationPolicy(.regular)
        let env = ProcessInfo.processInfo.environment
        let initialTab: SourceTab = env["AI_USAGE_TAB"]?.lowercased() == "codex" ? .codex : .cursor
        let root = RootPopover(
            initialTab: initialTab,
            settings: AppSettings.shared,
            cursorStore: CursorUsageStore.shared,
            codexStore: CodexUsageStore.shared
        )
        let hosting = NSHostingView(rootView: root)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 360),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "AI Usage"
        hosting.sizingOptions = [.preferredContentSize, .minSize, .maxSize]
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        debugWindow = window
    }

    func applicationWillTerminate(_ notification: Notification) {
        CursorUsageStore.shared.shutdown()
        CodexUsageStore.shared.shutdown()
    }
}
