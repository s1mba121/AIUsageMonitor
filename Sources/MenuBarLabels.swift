import SwiftUI

struct CursorMenuBarLabel: View {
    @ObservedObject var store: CursorUsageStore

    var body: some View {
        HStack(spacing: 5) {
            SourceTab.cursor.menuIcon
            Text(usage)
                .monospacedDigit()
        }
        .help(menuBarHelp)
    }

    private var usage: String {
        store.snapshot?.effectivePercent(now: Date()).map(Format.percent) ?? "—"
    }

    private var menuBarHelp: String {
        guard let snapshot = store.snapshot else { return "Cursor / Grok" }
        return localized("menu.usage", snapshot.limitTitle, usage)
    }
}

struct CodexMenuBarLabel: View {
    @ObservedObject var store: CodexUsageStore

    var body: some View {
        HStack(spacing: 4) {
            SourceTab.codex.menuIcon
            Text(labelText)
                .monospacedDigit()
        }
        .help(menuBarHelp)
    }

    private var labelText: String {
        guard let limits = store.snapshot?.rateLimits else { return "—" }
        let now = Date()
        let primary = CodexUsageMath.effectivePercent(limits.primary, now: now).map { Format.percentShort($0) }
        let secondary = CodexUsageMath.effectivePercent(limits.secondary, now: now).map { Format.percentShort($0) }
        switch (primary, secondary) {
        case let (p?, s?): return "\(p) · \(s)"
        case let (p?, nil): return p
        case let (nil, s?): return localized("menu.week", s)
        case (nil, nil): return "—"
        }
    }

    private var menuBarHelp: String {
        guard let limits = store.snapshot?.rateLimits else { return "ChatGPT Codex" }
        let now = Date()
        let primary = CodexUsageMath.effectivePercent(limits.primary, now: now).map { Format.percent($0) } ?? "—"
        let secondary = CodexUsageMath.effectivePercent(limits.secondary, now: now).map { Format.percent($0) } ?? "—"
        return localized("menu.codexHelp", primary, secondary)
    }
}
