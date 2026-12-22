import SwiftUI

struct CursorMenuBarLabel: View {
    @ObservedObject var store: CursorUsageStore

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "cursorarrow.rays")
            Text(store.snapshot.map { Format.percent($0.percent) } ?? "—")
                .monospacedDigit()
        }
        .help(menuBarHelp)
    }

    private var menuBarHelp: String {
        guard let snapshot = store.snapshot else { return "Cursor / Grok" }
        return "Cursor / Grok · недельный пул: \(Format.percent(snapshot.percent))"
    }
}

struct CodexMenuBarLabel: View {
    @ObservedObject var store: CodexUsageStore

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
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
        case let (nil, s?): return "нед \(s)"
        case (nil, nil): return "—"
        }
    }

    private var menuBarHelp: String {
        guard let limits = store.snapshot?.rateLimits else { return "ChatGPT Codex" }
        let now = Date()
        let primary = CodexUsageMath.effectivePercent(limits.primary, now: now).map { Format.percent($0) } ?? "—"
        let secondary = CodexUsageMath.effectivePercent(limits.secondary, now: now).map { Format.percent($0) } ?? "—"
        return "Codex · 5 часов: \(primary) · неделя: \(secondary)"
    }
}
