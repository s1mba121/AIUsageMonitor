import Foundation
import Combine

@MainActor
final class ClaudeUsageStore: ObservableObject {
    static let shared = ClaudeUsageStore(preferences: ClaudePreferences())

    @Published private(set) var snapshot: ClaudeSnapshot?
    @Published private(set) var isLoading = false
    @Published private var readIssue: ClaudeReadIssue?
    @Published var refreshInterval: TimeInterval = 30 {
        didSet {
            if oldValue != refreshInterval, started {
                restartTimer()
            }
        }
    }

    let preferences: ClaudePreferences
    let statusline: ClaudeStatuslineController
    private let reader: ClaudeSessionReader
    private var timerTask: Task<Void, Never>?
    private var isRefreshing = false
    private var started = false

    init(
        preferences: ClaudePreferences,
        configDirectory: URL? = nil,
        homeDirectory: URL? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.preferences = preferences
        let home = homeDirectory ?? ClaudePaths.homeDirectory(environment: environment)
        let config = configDirectory ?? ClaudePaths.configDirectory(environment: environment, home: home)
        self.statusline = ClaudeStatuslineController(
            configDirectory: config,
            homeDirectory: home,
            environment: environment
        )
        self.reader = ClaudeSessionReader(
            configDirectory: config,
            homeDirectory: home,
            environment: environment
        )
        self.statusline.onChange = { [weak self] in self?.refresh() }
    }

    var errorMessage: String? { snapshot == nil ? readIssue?.message : nil }
    var warningMessage: String? { snapshot == nil ? nil : readIssue?.message }

    func start() {
        guard !started else { return }
        started = true
        restartTimer()
        refresh()
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        isLoading = true
        statusline.refreshState()

        Task { [weak self] in
            guard let self else { return }
            let local = await self.reader.read()
            let now = Date()
            self.readIssue = local.issue
            self.statusline.refreshState()
            // Nothing readable: keep the previous snapshot instead of showing zeros.
            if local.issue == nil || !local.records.isEmpty || local.statusline != nil {
                self.snapshot = self.buildSnapshot(local: local, now: now)
                UsageAlerts.shared.evaluate(self.alertLimits)
            }
            self.isLoading = false
            self.isRefreshing = false
        }
    }

    func shutdown() {
        timerTask?.cancel()
        timerTask = nil
    }

    private func restartTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let interval = self?.refreshInterval else { break }
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                guard !Task.isCancelled else { break }
                self?.refresh()
            }
        }
    }

    private func buildSnapshot(local: ClaudeLocalData, now: Date) -> ClaudeSnapshot {
        let limits = local.statusline?.rateLimits?.current(observedAt: local.statusline?.capturedAt, now: now)
        let records = local.records

        let fiveStart: Date = {
            if let reset = limits?.fiveHour?.resetsAt, reset > now {
                return min(reset.addingTimeInterval(-5 * 3600), now)
            }
            return now.addingTimeInterval(-5 * 3600)
        }()
        let weekStart: Date = {
            if let reset = limits?.sevenDay?.resetsAt, reset > now {
                return min(reset.addingTimeInterval(-7 * 24 * 3600), now)
            }
            return now.addingTimeInterval(-7 * 24 * 3600)
        }()
        let monthStart = now.addingTimeInterval(-30 * 24 * 3600)

        let five = ClaudeUsageMath.aggregate(records, from: fiveStart, to: now)
        let week = ClaudeUsageMath.aggregate(records, from: weekStart, to: now)
        let month = ClaudeUsageMath.aggregate(records, from: monthStart, to: now)

        let dailyMap = ClaudeUsageMath.dailyTotals(records, now: now)
        let summary = ClaudeUsageMath.localSummary(records: records, daily: dailyMap, now: now)

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var points: [ClaudeDailyPoint] = []
        for offset in stride(from: 13, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let key = Format.dayKey(day)
            points.append(ClaudeDailyPoint(id: key, date: day, tokens: dailyMap[key] ?? 0))
        }

        let sessions = Set(records.map(\.sessionID).filter { !$0.isEmpty }).count
        return ClaudeSnapshot(
            rateLimits: local.statusline?.rateLimits,
            planName: "Claude Code",
            email: local.email,
            fiveHours: five,
            week: week,
            month: month,
            daily: points,
            summary: summary,
            updatedAt: now,
            hasLocalData: !records.isEmpty,
            sessionsCount: sessions,
            ratesObservedAt: local.statusline?.capturedAt
        )
    }
}
