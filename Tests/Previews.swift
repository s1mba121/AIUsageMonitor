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
        let headless = CommandLine.arguments.contains("--headless")
        if !headless { _ = NSApplication.shared }
        let saved = UserDefaults.standard.object(forKey: AppLanguage.preferenceKey)
        defer { UserDefaults.standard.set(saved, forKey: AppLanguage.preferenceKey) }
        precondition(AppLanguage.preferred(in: ["ru-RU", "en"]) == .russian)
        precondition(AppLanguage.preferred(in: ["de", "en-GB"]) == .english)
        precondition(AppLanguage.preferred(in: ["fr"]) == .english)
        precondition(CursorPeriod(saved: "30 дней") == .monthly)
        precondition(CodexPeriod(saved: "5ч") == .fiveHours)
        precondition(menuBarPercent(64, remaining: true) == 36)
        precondition(menuBarPercent(nil, remaining: true) == nil)
        precondition(menuBarPercent(106, remaining: true) == 0)
        precondition(menuBarPercent(106, remaining: false) == 106)
        try checkTranslations()
        try checkInstallerCleanup()
        checkUsageAlerts()
        try WidgetTests.checkSnapshot()
        if !headless { try WidgetTests.render() }
        if !headless { try checkWindows() }
        for language in AppLanguage.allCases {
            AppSettings.shared.language = language
            precondition(AppLanguage.current == language)
            checkFormatting(language)
            if !headless { try renderExamples(language) }
            print("Passed checks for \(language.rawValue)")
        }
    }

    @MainActor static func checkWindows() throws {
        let bundle = Bundle(url: URL(fileURLWithPath: "build/Preview.app"))!
        let windows = AppWindows(bundle: bundle)
        for language in AppLanguage.allCases {
            AppSettings.shared.language = language
            for (window, name, key) in [(windows.preferences, "settings", "menu.settings"),
                                        (windows.about, "about", "menu.about")] {
                let view = window.contentView!
                for (theme, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    window.appearance = NSAppearance(named: appearance)
                    RunLoop.main.run(until: Date().addingTimeInterval(0.35))
                    view.layoutSubtreeIfNeeded()
                    precondition(window.title == localized(key))
                    precondition(view.bounds.width > 0 && view.bounds.height > 0)
                    let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                    view.cacheDisplay(in: view.bounds, to: bitmap)
                    let file = "build/\(language.rawValue)-\(name)-\(theme).png"
                    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
                }
            }
        }
        let settingsWindow = windows.preferences
        let aboutWindow = windows.about
        settingsWindow.close()
        aboutWindow.close()
        precondition(windows.preferences === settingsWindow && windows.about === aboutWindow)
        precondition(!settingsWindow.isReleasedWhenClosed && !aboutWindow.isReleasedWhenClosed)
    }

    static func checkFormatting(_ language: AppLanguage) {
        let date = Date()
        let expired = CodexRateWindow(usedPercent: 70, windowMinutes: 300, resetsAt: date)
        precondition(CodexUsageMath.effectivePercent(expired, now: date) == nil)
        let soon = Format.resetLabel(date.addingTimeInterval(35), now: date)
        if language == .english {
            precondition(soon == "Resets in under a minute")
            precondition(Format.requests(1) == "1 request" && Format.requests(21) == "21 requests")
            precondition(Format.percent(42.6) == "42.6%")
            precondition(CursorPeriod.monthly.title == "30 days")
        } else {
            precondition(soon == "Сброс в течение минуты")
            precondition(Format.requests(21) == "21 запрос" && Format.requests(112) == "112 запросов")
            precondition(Format.requests(22) == "22 запроса" && Format.requests(11) == "11 запросов")
            precondition(Format.percent(42.6) == "42,6%")
            precondition(CursorPeriod.monthly.title == "30 дней")
        }
    }

    static func checkTranslations() throws {
        func placeholders(_ language: AppLanguage) throws -> [String: Int] {
            let url = language.bundle.url(forResource: "Localizable", withExtension: "strings")!
            let strings = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as! [String: String]
            precondition(!strings.isEmpty && !strings.values.contains(""))
            return strings.mapValues { $0.components(separatedBy: "%@").count - 1 }
        }
        let english = try placeholders(.english)
        let russian = try placeholders(.russian)
        precondition(english == russian)
        print("Checked \(english.count) translations and placeholders")
    }

    @MainActor static func renderExamples(_ language: AppLanguage) throws {
        cursor.errorMessage = nil
        codex.warningMessage = nil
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
        try png.write(to: URL(fileURLWithPath: "build/\(language.rawValue)-menu.png"))
        for tab in SourceTab.allCases {
            try render(tab, theme: .light, name: tab.rawValue)
            try render(tab, theme: .dark, name: tab.rawValue + "-dark")
        }
        codex.snapshot = sample(date.addingTimeInterval(35), percent: 100)
        try render(.codex, theme: .light, name: "blocked")
        codex.snapshot = sample(date.addingTimeInterval(-3600))
        codex.warningMessage = localized("codex.refreshError", localized("codex.timeout"))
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
        cursor.errorMessage = localized("cursor.signIn")
        try render(.cursor, theme: .light, name: "error")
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
        let filename = AppLanguage.current.rawValue + "-" + name
        print(filename, host.bounds.size)
        precondition(host.bounds.width == 360 && host.bounds.height <= 756)
        func capture() -> Data {
            let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: image)
            return image.representation(using: .png, properties: [:])!
        }
        let original = capture()
        try original.write(to: URL(fileURLWithPath: "build/\(filename).png"))
        if filename == "en-cursor" {
            AppSettings.shared.language = .russian
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            host.layoutSubtreeIfNeeded()
            let switched = capture()
            precondition(switched != original)
            try switched.write(to: URL(fileURLWithPath: "build/switched-to-ru.png"))
            AppSettings.shared.language = .english
        }
    }
}
