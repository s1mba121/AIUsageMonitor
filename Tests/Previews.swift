import AppKit
import SwiftUI

// The preview target never links the API clients, Keychain or local session readers.
@MainActor
final class PreviewCursorProvider: UsageProvider, ObservableObject {
    @Published var snapshot: CursorSnapshot?
    @Published var failureMessage: String?
    @Published var isLoading = false
    var refreshInterval: TimeInterval = 30
    let preferences = CursorPreferences()

    var descriptor: ProviderDescriptor {
        ProviderDescriptor(id: "cursor", title: "Cursor",
                           dashboard: URL(string: "https://cursor.com/dashboard")!,
                           dashboardTitle: localized("menu.cursor"), iconName: "cursor",
                           systemSymbol: "cursorarrow.rays", appName: "Cursor", colorIconName: nil)
    }
    var hasContent: Bool { snapshot != nil }
    var updatedAt: Date? { snapshot?.updatedAt }
    var warningMessage: String? { snapshot == nil ? nil : failureMessage }
    var errorMessage: String? { snapshot == nil ? failureMessage : nil }
    var errorIcon: String { "key.slash" }
    var errorTitle: String { localized("cursor.loadError") }
    var loadingTitle: String { localized("cursor.loading") }
    var loadingHint: String { localized("cursor.loadingHint") }
    var refreshHelp: String { localized("refresh.cursor") }
    var alertLimits: [UsageLimit] { [] }

    func start() {}
    func refresh() {}
    func shutdown() {}

    func makeContent() -> AnyView {
        guard let snapshot else { return AnyView(EmptyView()) }
        return AnyView(CursorUsagePanel(snapshot: snapshot, preferences: preferences))
    }

    func menuBar(remaining: Bool) -> ProviderMenuBar {
        let usage = menuBarPercent(snapshot?.effectivePercent(now: Date()), remaining: remaining)
            .map(Format.percent) ?? "—"
        let help = snapshot.map { localized(remaining ? "menu.remaining" : "menu.usage", $0.limitTitle, usage) }
            ?? "Cursor / Grok"
        return ProviderMenuBar(text: usage, help: help)
    }

    func widgetContribution() -> WidgetSnapshot.Provider? {
        guard let snapshot,
              let limit = WidgetSnapshot.Limit(snapshot.effectivePercent(now: Date()),
                                                reset: snapshot.resetAt, observed: snapshot.updatedAt) else { return nil }
        return WidgetSnapshot.Provider(id: "cursor", title: "Cursor", icon: "cursor",
                                       symbol: descriptor.systemSymbol,
                                       gauges: [.init(id: "quota", title: snapshot.limitTitle, limit: limit)])
    }
}

@MainActor
final class PreviewCodexProvider: UsageProvider, ObservableObject {
    @Published var snapshot: CodexSnapshot?
    @Published var failureMessage: String?
    @Published var isLoading = false
    var refreshInterval: TimeInterval = 30
    let preferences = CodexPreferences()

    var descriptor: ProviderDescriptor {
        ProviderDescriptor(id: "codex", title: "Codex",
                           dashboard: URL(string: "https://chatgpt.com/settings/usage")!,
                           dashboardTitle: localized("menu.codex"), iconName: "codex",
                           systemSymbol: "chevron.left.forwardslash.chevron.right", appName: "Codex",
                           colorIconName: "codex-color")
    }
    var hasContent: Bool { snapshot != nil }
    var updatedAt: Date? { snapshot?.updatedAt }
    var warningMessage: String? { snapshot == nil ? nil : failureMessage }
    var errorMessage: String? { snapshot == nil ? failureMessage : nil }
    var errorIcon: String { "exclamationmark.triangle" }
    var errorTitle: String { localized("codex.loadError") }
    var loadingTitle: String { localized("codex.loading") }
    var loadingHint: String { localized("codex.loadingHint") }
    var refreshHelp: String { localized("refresh.codex") }
    var statusNote: String? { snapshot?.limitsAreLive == false ? localized("refresh.local") : nil }
    var alertLimits: [UsageLimit] { [] }

    func start() {}
    func refresh() {}
    func shutdown() {}

    func makeContent() -> AnyView {
        guard let snapshot else { return AnyView(EmptyView()) }
        return AnyView(CodexUsagePanel(snapshot: snapshot, preferences: preferences))
    }

    func menuBar(remaining: Bool) -> ProviderMenuBar {
        guard let limits = snapshot?.rateLimits else { return ProviderMenuBar(text: "—", help: "ChatGPT Codex") }
        let now = Date()
        let primary = menuBarPercent(CodexUsageMath.effectivePercent(limits.primary, now: now), remaining: remaining)
        let secondary = menuBarPercent(CodexUsageMath.effectivePercent(limits.secondary, now: now), remaining: remaining)
        let text: String
        switch (primary.map(Format.percentShort), secondary.map(Format.percentShort)) {
        case let (p?, s?): text = "\(p) · \(s)"
        case let (p?, nil): text = p
        case let (nil, s?): text = localized("menu.week", s)
        default: text = "—"
        }
        return ProviderMenuBar(text: text, help: localized(remaining ? "menu.codexRemaining" : "menu.codexHelp",
                                                          primary.map(Format.percent) ?? "—",
                                                          secondary.map(Format.percent) ?? "—"))
    }

    func widgetContribution() -> WidgetSnapshot.Provider? {
        guard let snapshot else { return nil }
        let observed = snapshot.limitsObservedAt ?? snapshot.updatedAt
        var gauges: [WidgetSnapshot.Gauge] = []
        if let primary = snapshot.rateLimits?.primary,
           let limit = WidgetSnapshot.Limit(primary.usedPercent, reset: primary.resetsAt, observed: observed) {
            gauges.append(.init(id: "primary", title: localized("period.hours5"), limit: limit))
        }
        if let secondary = snapshot.rateLimits?.secondary,
           let limit = WidgetSnapshot.Limit(secondary.usedPercent, reset: secondary.resetsAt, observed: observed) {
            gauges.append(.init(id: "secondary", title: localized("limit.week"), limit: limit))
        }
        guard !gauges.isEmpty else { return nil }
        return WidgetSnapshot.Provider(id: "codex", title: "Codex", icon: "codex",
                                       symbol: descriptor.systemSymbol, gauges: gauges)
    }
}

@MainActor
final class PreviewClaudeProvider: UsageProvider, ObservableObject {
    @Published var snapshot: ClaudeSnapshot?
    @Published var failureMessage: String?
    @Published var isLoading = false
    var refreshInterval: TimeInterval = 30
    let preferences = ClaudePreferences()
    let statusline: ClaudeStatuslineController

    init() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("aiusage-preview-claude", isDirectory: true)
        statusline = ClaudeStatuslineController(configDirectory: directory, homeDirectory: directory)
    }

    var descriptor: ProviderDescriptor {
        ProviderDescriptor(id: "claude", title: "Claude",
                           dashboard: URL(string: "https://claude.ai/settings/usage")!,
                           dashboardTitle: localized("menu.claude"), iconName: "claude",
                           systemSymbol: "sparkles", appName: nil, colorIconName: "claude-color")
    }
    var hasContent: Bool { snapshot != nil }
    var updatedAt: Date? { snapshot?.updatedAt }
    var warningMessage: String? { snapshot == nil ? nil : failureMessage }
    var errorMessage: String? { snapshot == nil ? failureMessage : nil }
    var errorIcon: String { "exclamationmark.triangle" }
    var errorTitle: String { localized("claude.loadError") }
    var loadingTitle: String { localized("claude.loading") }
    var loadingHint: String { localized("claude.loadingHint") }
    var refreshHelp: String { localized("refresh.claude") }
    var statusNote: String? { snapshot == nil ? nil : localized("refresh.local") }
    var alertLimits: [UsageLimit] { [] }

    func start() {}
    func refresh() {}
    func shutdown() {}

    func makeContent() -> AnyView {
        guard let snapshot else { return AnyView(EmptyView()) }
        return AnyView(ClaudeUsagePanel(snapshot: snapshot, preferences: preferences, statusline: statusline))
    }

    func menuBar(remaining: Bool) -> ProviderMenuBar {
        guard let limits = snapshot?.rateLimits else { return ProviderMenuBar(text: "—", help: "Claude Code") }
        let now = Date()
        let primary = menuBarPercent(ClaudeUsageMath.effectivePercent(limits.fiveHour, now: now), remaining: remaining)
        let secondary = menuBarPercent(ClaudeUsageMath.effectivePercent(limits.sevenDay, now: now), remaining: remaining)
        let text: String
        switch (primary.map(Format.percentShort), secondary.map(Format.percentShort)) {
        case let (p?, s?): text = "\(p) · \(s)"
        case let (p?, nil): text = p
        case let (nil, s?): text = localized("menu.week", s)
        default: text = "—"
        }
        return ProviderMenuBar(text: text, help: localized(remaining ? "menu.claudeRemaining" : "menu.claudeHelp",
                                                          primary.map(Format.percent) ?? "—",
                                                          secondary.map(Format.percent) ?? "—"))
    }

    func widgetContribution() -> WidgetSnapshot.Provider? {
        guard let snapshot else { return nil }
        let now = Date()
        var gauges: [WidgetSnapshot.Gauge] = []
        func append(_ id: String, _ title: String, _ window: ClaudeRateWindow?) {
            guard let window,
                  let used = ClaudeUsageMath.effectivePercent(window, now: now),
                  let limit = WidgetSnapshot.Limit(used, reset: window.resetsAt, observed: snapshot.updatedAt) else { return }
            gauges.append(.init(id: id, title: title, limit: limit))
        }
        append("primary", localized("period.hours5"), snapshot.rateLimits?.fiveHour)
        append("secondary", localized("limit.week"), snapshot.rateLimits?.sevenDay)
        guard !gauges.isEmpty else { return nil }
        return WidgetSnapshot.Provider(id: "claude", title: "Claude Code", icon: "claude",
                                       symbol: descriptor.systemSymbol, gauges: gauges)
    }
}

@MainActor private let cursor = PreviewCursorProvider()
@MainActor private let codex = PreviewCodexProvider()
@MainActor private let claude = PreviewClaudeProvider()

@MainActor extension ProviderRegistry {
    static let shared = ProviderRegistry(providers: [cursor, codex, claude])
}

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
        checkClaudeHistory()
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
        cursor.failureMessage = nil
        codex.failureMessage = nil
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

        let claudeDaily: [ClaudeDailyPoint] = [8, 24, 11, 0, 17, 7, 11, 12, 4, 18, 12, 20, 9, 15].enumerated().map { index, value in
            let day = date.addingTimeInterval(Double(index - 13) * 86400)
            return ClaudeDailyPoint(id: Format.dayKey(day), date: day, tokens: Int64(value) * 1000000)
        }
        let claudeWeek = ClaudePeriodUsage(
            totals: .init(input: 1480000, cacheWrite: 12400000, cacheRead: 82400000, output: 9200000, requests: 412),
            models: [.init(name: "claude-sonnet-4-5", tokens: 78000000),
                     .init(name: "claude-opus-4-1", tokens: 27300000)]
        )
        let claudeLimits = ClaudeRateLimits(
            fiveHour: .init(usedPercent: 61, resetsAt: date.addingTimeInterval(8000)),
            sevenDay: .init(usedPercent: 43, resetsAt: reset),
            spend: .init(usedPercent: 60, resetsAt: reset, usedUSD: 120, limitUSD: 200, period: "monthly")
        )
        claude.snapshot = ClaudeSnapshot(
            rateLimits: claudeLimits, planName: "Claude Code", email: email,
            fiveHours: claudeWeek, week: claudeWeek, month: claudeWeek, daily: claudeDaily,
            summary: .init(lifetimeTokens: 1240000000, peakDailyTokens: 45200000,
                           currentStreakDays: 10, longestStreakDays: 15),
            updatedAt: date, hasLocalData: true, sessionsCount: 12, ratesObservedAt: date
        )

        let labels = HStack(spacing: 16) {
            ProviderMenuBarLabel(provider: cursor)
            ProviderMenuBarLabel(provider: codex)
            ProviderMenuBarLabel(provider: claude)
        }
        let menu = ImageRenderer(content: labels.padding(8).foregroundStyle(.black).background(.white))
        menu.scale = 2
        let png = NSBitmapImageRep(cgImage: menu.cgImage!).representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: "build/\(language.rawValue)-menu.png"))
        for provider in ProviderRegistry.shared.providers {
            try render(provider.id, theme: .light, name: provider.id)
            try render(provider.id, theme: .dark, name: provider.id + "-dark")
        }
        codex.snapshot = sample(date.addingTimeInterval(35), percent: 100)
        try render("codex", theme: .light, name: "blocked")
        codex.snapshot = sample(date.addingTimeInterval(-3600))
        codex.failureMessage = localized("codex.refreshError", localized("codex.timeout"))
        try render("codex", theme: .dark, name: "expired")
        var longUsage = usage
        longUsage.models[0] = CursorModelUsage(name: String(repeating: "long-model-name-", count: 8), tokens: 7625000, costCents: 0)
        cursor.snapshot = CursorSnapshot(percent: 78.9, periodStart: date, resetAt: reset,
                                          planName: "Cursor Pro", email: String(repeating: "alex", count: 20) + "@example.com",
                                          weekly: longUsage, monthly: usage, prepaidCents: 0, onDemandSpentCents: 0,
                                          hasAvailableUsage: true, updatedAt: date)
        try render("cursor", theme: .light, name: "long")
        precondition(cursor.snapshot?.effectivePercent(now: reset) == nil)
        cursor.snapshot = CursorSnapshot(percent: nil, periodStart: date, resetAt: nil,
                                         planName: "Cursor", email: "", weekly: .empty, monthly: usage,
                                         prepaidCents: 0, onDemandSpentCents: 0, hasAvailableUsage: true,
                                         updatedAt: date, isGrokPool: false)
        try render("cursor", theme: .dark, name: "missing")
        cursor.snapshot = nil
        cursor.failureMessage = localized("cursor.signIn")
        try render("cursor", theme: .light, name: "error")
        claude.snapshot = ClaudeSnapshot(
            rateLimits: nil, planName: "Claude Code", email: "",
            fiveHours: .empty, week: claudeWeek, month: claudeWeek, daily: claudeDaily,
            summary: .init(lifetimeTokens: 1240000000, peakDailyTokens: 45200000,
                           currentStreakDays: 10, longestStreakDays: 15),
            updatedAt: date, hasLocalData: false, sessionsCount: 0
        )
        try render("claude", theme: .dark, name: "claude-no-limits")
    }

    @MainActor static func render(_ providerID: String, theme: ColorScheme, name: String) throws {
        let root = RootPopover(initialProviderID: providerID, settings: .shared, registry: .shared)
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