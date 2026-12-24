import SwiftUI

struct CursorUsagePanel: View {
    let snapshot: CursorSnapshot
    @ObservedObject var preferences: CursorPreferences

    var body: some View {
        AccountLine(plan: snapshot.planName, email: snapshot.email)
        TimelineView(.everyMinute) { _ in
            let now = Date()
            LimitRow(title: snapshot.limitTitle, used: snapshot.effectivePercent(now: now),
                     reset: snapshot.resetAt, now: now, blocked: !snapshot.hasAvailableUsage,
                     hint: localized("cursor.check"))
            .help(snapshot.isGrokPool
                  ? localized("cursor.grokHint")
                  : localized("cursor.planHint"))
        }
        let period = snapshot.period(preferences.period)
        let totals = period.totals
        UsageBreakdown(
            total: totals.total, input: totals.input, output: totals.output,
            cached: totals.cacheRead, requests: period.requests,
            detail: localized("tokens.cost", Format.dollars(cents: totals.costCents)),
            detailHelp: localized("tokens.costHelp"),
            models: period.models.map { ModelUsage(name: $0.name, tokens: $0.tokens) },
            monthTotal: snapshot.monthly.totals.total,
            showMonth: { preferences.period = .monthly }
        ) {
            Picker(localized("period.cursor"), selection: $preferences.period) {
                ForEach(CursorPeriod.allCases) { Text($0.title).tag($0) }
            }
        }
    }
}
