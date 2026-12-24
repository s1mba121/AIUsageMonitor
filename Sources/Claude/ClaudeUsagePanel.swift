import SwiftUI

struct ClaudeUsagePanel: View {
    let snapshot: ClaudeSnapshot
    @ObservedObject var preferences: ClaudePreferences
    @ObservedObject var statusline: ClaudeStatuslineController

    var body: some View {
        AccountLine(plan: snapshot.planName, email: snapshot.email)
        TimelineView(.everyMinute) { _ in
            let now = Date()
            let limits = snapshot.rateLimits
            VStack(alignment: .leading, spacing: 12) {
                LimitRow(
                    title: localized("period.hours5"),
                    used: ClaudeUsageMath.effectivePercent(limits?.fiveHour, now: now),
                    reset: limits?.fiveHour?.resetsAt,
                    now: now,
                    hint: limits == nil ? localized("claude.limitsHint") : nil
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
        ClaudeActivityPanel(points: snapshot.daily, summary: snapshot.summary)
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

private struct ClaudeStatuslineSetupBox: View {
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
            Text(localized("claude.statuslineDetail"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if statusline.isInstalled, statusline.hasPreviousCommand {
                Text(localized("claude.statuslineChain"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let error = statusline.lastError {
                ErrorBanner(text: localized(error.messageKey))
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct ClaudeActivityPanel: View {
    let points: [ClaudeDailyPoint]
    let summary: ClaudeAccountSummary
    @State private var hoveredID: String?

    var body: some View {
        let peak = max(points.map(\.tokens).max() ?? 0, 1)
        let hovered = points.first { $0.id == hoveredID }
        VStack(spacing: 9) {
            HStack {
                Text(localized("activity")).font(.headline)
                Spacer()
                Group {
                    if let hovered {
                        Text("\(Format.dayLabel(hovered.date)) · \(Format.compactTokens(hovered.tokens))")
                    } else {
                        Text(localized("activity.local"))
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(points) { point in
                    let active = point.id == (hoveredID ?? points.last?.id)
                    let height = 40 * Double(point.tokens) / Double(peak)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(active ? Color.accentColor : Color.secondary.opacity(0.46))
                        .frame(height: point.tokens == 0 ? 2 : max(4, height))
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .bottom)
                        .contentShape(Rectangle())
                        .onHover { inside in
                            if inside { hoveredID = point.id }
                            else if hoveredID == point.id { hoveredID = nil }
                        }
                        .help("\(Format.dayLabel(point.date)) · \(Format.number(point.tokens))")
                        .accessibilityLabel("\(Format.dayLabel(point.date)) · \(Format.number(point.tokens))")
                }
            }
            HStack {
                stat(localized("activity.lifetime"), summary.lifetimeTokens.map(Format.compactTokens) ?? "—")
                stat(localized("activity.peak"), summary.peakDailyTokens.map(Format.compactTokens) ?? "—")
                stat(localized("activity.streak"), summary.currentStreakDays.map(String.init) ?? "—")
                    .help(summary.longestStreakDays == 1
                          ? localized("activity.recordOne")
                          : localized("activity.record", Format.number(summary.longestStreakDays ?? 0)))
            }
        }
        .monospacedDigit()
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 12)).foregroundStyle(.secondary)
            Text(value).font(.body.weight(.medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
