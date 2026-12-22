import AppKit
import SwiftUI

// The preview target never links the API clients, Keychain or local session readers.
@MainActor
final class PreviewStore<Snapshot>: ObservableObject {
    @Published var snapshot: Snapshot?
    var refreshInterval: TimeInterval = 30
    var errorMessage: String?
    var warningMessage: String?
    var isLoading = false
    func start() {}
    func refresh() {}
}

typealias CursorUsageStore = PreviewStore<CursorSnapshot>
typealias CodexUsageStore = PreviewStore<CodexSnapshot>

extension PreviewStore where Snapshot == CodexSnapshot {
    static var shared: CodexUsageStore { codex }
}

extension PreviewStore where Snapshot == CursorSnapshot {
    static var shared: CursorUsageStore { cursor }
}

@MainActor private let cursor = CursorUsageStore()
@MainActor private let codex = CodexUsageStore()

@main
struct Previews {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let date = Date()
        let reset = date.addingTimeInterval(184320)
        let email = "alex@example.com"
        let usage = CursorPeriodUsage(
            totals: .init(input: 3214000, output: 1799000, cacheRead: 7312000, costCents: 2840),
            models: [.init(name: "composer-2", tokens: 7625000, costCents: 0),
                     .init(name: "grok-code-fast-1", tokens: 4600000, costCents: 0),
                     .init(name: "claude-sonnet-4-6", tokens: 80000, costCents: 0),
                     .init(name: "auto", tokens: 20000, costCents: 0)],
            requests: 322)
        cursor.snapshot = CursorSnapshot(percent: 42.6, periodStart: date, resetAt: reset,
                                          planName: "Cursor Pro", email: email, weekly: usage, monthly: usage,
                                          prepaidCents: 0, onDemandSpentCents: 0, hasAvailableUsage: true, updatedAt: date)

        let daily: [CodexDailyPoint] = [8, 24, 11, 0, 17, 7, 11, 12, 4, 18, 12, 20, 9, 15].enumerated().map { index, value in
            let day = date.addingTimeInterval(Double(index - 13) * 86400)
            return CodexDailyPoint(id: Format.dayKey(day), date: day, tokens: Int64(value) * 1000000)
        }
        let week = CodexPeriodUsage(
            totals: .init(input: 108000000, cached: 72000000, output: 12000000, reasoning: 1860000, total: 120000000, requests: 1587),
            models: [.init(name: "gpt-5.4", tokens: 82000000), .init(name: "gpt-5.3-codex", tokens: 38000000)])
        func sample(_ primaryReset: Date, percent: Double = 64) -> CodexSnapshot {
            let limits = CodexRateLimits(
                primary: .init(usedPercent: percent, windowMinutes: 300, resetsAt: primaryReset),
                secondary: .init(usedPercent: 32, windowMinutes: 10080, resetsAt: reset),
                planType: "plus", creditsBalance: "20", hasCredits: true, unlimitedCredits: false, resetCredits: 1, limitId: nil)
            return CodexSnapshot(rateLimits: limits, planName: "ChatGPT Plus", email: email, fiveHours: .empty,
                                 week: week, month: week, daily: daily,
                                 summary: .init(lifetimeTokens: 1110000000, peakDailyTokens: 45200000,
                                                currentStreakDays: 10, longestStreakDays: 15, isAccountWide: true),
                                 updatedAt: date, limitsAreLive: true, hasLocalData: true, sessionsCount: 15)
        }
        codex.snapshot = sample(date.addingTimeInterval(8000))
        let labels = HStack(spacing: 16) {
            CursorMenuBarLabel(store: cursor)
            CodexMenuBarLabel(store: codex)
        }
        let menu = ImageRenderer(content: labels.padding(8).foregroundStyle(.black).background(.white))
        menu.scale = 2
        let png = NSBitmapImageRep(cgImage: menu.cgImage!).representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: "build/menu.png"))
        for tab in SourceTab.allCases {
            try render(tab, theme: .light, name: tab.rawValue)
            try render(tab, theme: .dark, name: tab.rawValue + "-dark")
        }
        codex.snapshot = sample(date.addingTimeInterval(35), percent: 100)
        try render(.codex, theme: .light, name: "blocked")
        codex.snapshot = sample(date.addingTimeInterval(-3600))
        codex.warningMessage = "Не удалось обновить лимиты. Данные могут быть устаревшими."
        try render(.codex, theme: .dark, name: "expired")
        var longUsage = usage
        longUsage.models[0] = CursorModelUsage(name: String(repeating: "long-model-name-", count: 8), tokens: 7625000, costCents: 0)
        cursor.snapshot = CursorSnapshot(percent: 78.9, periodStart: date, resetAt: reset,
                                          planName: "Cursor Pro", email: String(repeating: "alex", count: 20) + "@example.com",
                                          weekly: longUsage, monthly: usage, prepaidCents: 0, onDemandSpentCents: 0,
                                          hasAvailableUsage: true, updatedAt: date)
        try render(.cursor, theme: .light, name: "long")
        precondition(cursor.snapshot?.effectivePercent(now: reset) == nil)
        cursor.snapshot = CursorSnapshot(percent: nil, periodStart: date, resetAt: nil,
                                         planName: "Cursor", email: "", weekly: .empty, monthly: usage,
                                         prepaidCents: 0, onDemandSpentCents: 0, hasAvailableUsage: true,
                                         updatedAt: date, isGrokPool: false)
        try render(.cursor, theme: .dark, name: "missing")
        cursor.snapshot = nil
        cursor.errorMessage = "Войдите в Cursor и повторите попытку."
        try render(.cursor, theme: .light, name: "error")
        precondition(CodexUsageMath.effectivePercent(codex.snapshot?.rateLimits?.primary, now: date) == nil)
        precondition(Format.resetLabel(date.addingTimeInterval(35), now: date) == "Сброс в течение минуты")
        precondition(Format.requests(21) == "21 запрос" && Format.requests(112) == "112 запросов")
    }

    @MainActor static func render(_ tab: SourceTab, theme: ColorScheme, name: String) throws {
        let root = RootPopover(initialTab: tab, settings: .shared, cursorStore: cursor, codexStore: codex)
        let host = NSHostingView(rootView: root.environment(\.colorScheme, theme))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 600),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: theme == .dark ? .darkAqua : .aqua)
        window.contentView = host
        for _ in 0..<4 {
            window.setContentSize(host.fittingSize)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        }
        print(name, host.bounds.size)
        precondition(host.bounds.width == 360 && host.bounds.height <= 756)
        let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: image)
        let file = URL(fileURLWithPath: "build/\(name).png")
        try image.representation(using: .png, properties: [:])!.write(to: file)
    }
}
