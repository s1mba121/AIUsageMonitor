import SwiftUI

struct ClaudeUsagePanel: View {
    let snapshot: ClaudeSnapshot
    @ObservedObject var preferences: ClaudePreferences
    @ObservedObject var statusline: ClaudeStatuslineController

    var body: some View {
        AccountLine(plan: snapshot.planName, email: snapshot.email)
        TimelineView(.everyMinute) { _ in
            let now = Date()
            let limits = snapshot.currentLimits(at: now)
            VStack(alignment: .leading, spacing: 12) {
                LimitRow(
                    title: localized("period.hours5"),
                    used: ClaudeUsageMath.effectivePercent(limits?.fiveHour, now: now),
                    reset: limits?.fiveHour?.resetsAt,
                    now: now,
                    hint: limits == nil ? localized(snapshot.rateLimits == nil ? "claude.limitsHint" : "claude.stale") : nil
                )
                LimitRow(
                    title: localized("limit.week"),
                    used: ClaudeUsageMath.effectivePercent(limits?.sevenDay, now: now),
                    reset: limits?.sevenDay?.resetsAt,
                    now: now
                )
                if let spend = limits?.spend {
                    spendRow(spend, now: now)
                }
            }
        }
        let period = snapshot.period(preferences.period)
        let totals = period.totals
        UsageBreakdown(
            total: totals.total,
            input: totals.billedInput,
            output: totals.output,
            cached: totals.cacheRead,
            requests: totals.requests,
            detail: localized("tokens.cacheWrite", Format.compactTokens(totals.cacheWrite)),
            detailHelp: localized("tokens.cacheWriteHelp", Format.number(totals.cacheWrite)),
            models: period.models.map { ModelUsage(name: $0.name, tokens: $0.tokens) },
            monthTotal: snapshot.month.totals.total,
            showMonth: { preferences.period = .month }
        ) {
            Picker(localized("period.claude"), selection: $preferences.period) {
                ForEach(ClaudePeriod.allCases) { Text($0.title).tag($0) }
            }
        }
        Divider()
        ActivityPanel(points: snapshot.daily, summary: snapshot.summary, source: localized("activity.local"))
        if !snapshot.hasLocalData {
            Text(localized("claude.noSessions"))
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        ClaudeStatuslineSetupBox(statusline: statusline)
    }

    private func spendRow(_ spend: ClaudeSpendLimit, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LimitRow(
                title: claudeSpendTitle(spend.period),
                used: ClaudeUsageMath.effectivePercent(spend, now: now),
                reset: spend.resetsAt,
                now: now
            )
            if let used = spend.usedUSD, let limit = spend.limitUSD {
                Text(localized(
                    "limit.spendAmount",
                    Format.dollars(cents: used * 100),
                    Format.dollars(cents: limit * 100)
                ))
                .font(.callout)
                .foregroundStyle(.secondary)
            } else if let used = spend.usedUSD {
                Text(localized("limit.spendUsed", Format.dollars(cents: used * 100)))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct ClaudeStatuslineSetupBox: View {
    @ObservedObject var statusline: ClaudeStatuslineController

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(localized("claude.statuslineTitle")).fontWeight(.semibold)
                    HStack(spacing: 4) {
                        Image(systemName: statusline.isInstalled ? "checkmark.circle.fill" : "circle.dashed")
                            .font(.system(size: 11))
                            .foregroundStyle(statusline.isInstalled ? Color.green : Color.secondary)
                        Text(statusline.isInstalled
                             ? localized("claude.statuslineInstalled")
                             : localized("claude.statuslineNotInstalled"))
                        if let captured = statusline.cacheUpdatedAt {
                            Text("·")
                            Text(localized("claude.statuslineCaptured", Format.time(captured)))
                        }
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if statusline.isInstalled {
                    Button(localized("claude.statuslineDisable")) { statusline.disable() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                } else {
                    Button(localized("claude.statuslineEnable")) { statusline.enable() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }
            if !statusline.isInstalled {
                Text(localized("claude.statuslineDetail"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let error = statusline.lastError {
                ErrorBanner(text: localized(error.messageKey))
            }
        }
        .help(localized(statusline.isInstalled && statusline.hasPreviousCommand
                        ? "claude.statuslineChain"
                        : "claude.statuslineDetail"))
        .padding(10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}