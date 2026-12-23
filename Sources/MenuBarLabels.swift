import SwiftUI

func menuBarPercent(_ used: Double?, remaining: Bool) -> Double? {
    guard let used else { return nil }
    return remaining ? min(100, max(0, 100 - used)) : used
}

struct CursorMenuBarLabel: View {
    @ObservedObject private var settings = AppSettings.shared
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
        menuBarPercent(store.snapshot?.effectivePercent(now: Date()), remaining: settings.showRemaining).map(Format.percent) ?? "—"
    }

    private var menuBarHelp: String {
        guard let snapshot = store.snapshot else { return "Cursor / Grok" }
        return localized(settings.showRemaining ? "menu.remaining" : "menu.usage", snapshot.limitTitle, usage)
    }
}

struct CodexMenuBarLabel: View {
    @ObservedObject private var settings = AppSettings.shared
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
        let primary = menuBarPercent(CodexUsageMath.effectivePercent(limits.primary, now: now), remaining: settings.showRemaining).map { Format.percentShort($0) }
        let secondary = menuBarPercent(CodexUsageMath.effectivePercent(limits.secondary, now: now), remaining: settings.showRemaining).map { Format.percentShort($0) }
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
        let primary = menuBarPercent(CodexUsageMath.effectivePercent(limits.primary, now: now), remaining: settings.showRemaining).map { Format.percent($0) } ?? "—"
        let secondary = menuBarPercent(CodexUsageMath.effectivePercent(limits.secondary, now: now), remaining: settings.showRemaining).map { Format.percent($0) } ?? "—"
        return localized(settings.showRemaining ? "menu.codexRemaining" : "menu.codexHelp", primary, secondary)
    }
}
