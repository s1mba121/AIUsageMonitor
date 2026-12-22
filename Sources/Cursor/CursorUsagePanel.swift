import SwiftUI

struct CursorUsagePanel: View {
    let snapshot: CursorSnapshot
    @Binding var selectedPeriod: CursorPeriod

    var body: some View {
        AccountLine(plan: snapshot.planName, email: snapshot.email)
        TimelineView(.everyMinute) { _ in
            let now = Date()
            LimitRow(title: snapshot.limitTitle, used: snapshot.effectivePercent(now: now),
                     reset: snapshot.resetAt, now: now, blocked: !snapshot.hasAvailableUsage,
                     hint: "Проверьте лимиты в личном кабинете Cursor.")
            .help(snapshot.isGrokPool
                  ? "Лимит общий для Grok и Cursor. Ниже учтены только токены Cursor."
                  : "Недельный пул Grok недоступен. Данные тарифа взяты из Cursor.")
        }
        let period = snapshot.period(selectedPeriod)
        let totals = period.totals
        UsageBreakdown(
            total: totals.total, input: totals.input, output: totals.output,
            cached: totals.cacheRead, requests: period.requests,
            detail: "Стоимость ≈ \(Format.dollars(cents: totals.costCents))",
            detailHelp: "Оценка Cursor по тарифам моделей",
            models: period.models.map { ModelUsage(name: $0.name, tokens: $0.tokens) },
            monthTotal: snapshot.monthly.totals.total,
            showMonth: { selectedPeriod = .monthly }
        ) {
            Picker("Период Cursor", selection: $selectedPeriod) {
                ForEach(CursorPeriod.allCases) { Text($0.rawValue).tag($0) }
            }
        }
    }
}
