import SwiftUI

struct CodexUsagePanel: View {
    let snapshot: CodexSnapshot
    @ObservedObject var preferences: CodexPreferences

    var body: some View {
        AccountLine(plan: snapshot.planName, email: snapshot.email)
        TimelineView(.everyMinute) { _ in
            let now = Date()
            let limits = snapshot.rateLimits
            VStack(alignment: .leading, spacing: 12) {
                LimitRow(title: localized("period.hours5"), used: CodexUsageMath.effectivePercent(limits?.primary, now: now),
                         reset: limits?.primary?.resetsAt, now: now,
                         hint: limits?.secondary != nil ? nil : (snapshot.hasLocalData ? localized("codex.request") : localized("codex.signIn")))
                LimitRow(title: localized("limit.week"), used: CodexUsageMath.effectivePercent(limits?.secondary, now: now),
                         reset: limits?.secondary?.resetsAt, now: now)
                if let limits { credits(limits) }
            }
        }
        let period = snapshot.period(preferences.period)
        let totals = period.totals
        UsageBreakdown(
            total: totals.total, input: totals.freshInput, output: totals.output,
            cached: totals.cached, requests: totals.requests,
            detail: localized("tokens.reasoning", Format.compactTokens(totals.reasoning)),
            detailHelp: localized("tokens.reasoningHelp", Format.number(totals.reasoning)),
            models: period.models.map { ModelUsage(name: $0.name, tokens: $0.tokens) },
            monthTotal: snapshot.month.totals.total,
            showMonth: { preferences.period = .month }
        ) {
            Picker(localized("period.codex"), selection: $preferences.period) {
                ForEach(CodexPeriod.allCases) { Text($0.title).tag($0) }
            }
        }
        Divider()
        ActivityPanel(points: snapshot.daily, summary: snapshot.summary,
                      source: localized(snapshot.summary.isAccountWide ? "activity.account" : "activity.local"))
    }

    @ViewBuilder private func credits(_ limits: CodexRateLimits) -> some View {
        if limits.unlimitedCredits || (limits.hasCredits && limits.creditsBalance != nil) || limits.resetCredits > 0 {
            HStack {
                if limits.unlimitedCredits {
                    Text(localized("credits.unlimited"))
                } else if limits.hasCredits, let balance = limits.creditsBalance {
                    Text(localized("credits.balance", balance))
                }
                Spacer(minLength: 2)
                if limits.resetCredits > 0 {
                    Text(localized("credits.resets", Format.number(limits.resetCredits)))
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
    }
}