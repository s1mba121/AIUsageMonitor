import SwiftUI

struct CodexUsagePanel: View {
    let snapshot: CodexSnapshot
    @Binding var selectedPeriod: CodexPeriod

    var body: some View {
        AccountLine(plan: snapshot.planName, email: snapshot.email)
        TimelineView(.everyMinute) { _ in
            let now = Date()
            let limits = snapshot.rateLimits
            VStack(alignment: .leading, spacing: 12) {
                LimitRow(title: "5 часов", used: CodexUsageMath.effectivePercent(limits?.primary, now: now),
                         reset: limits?.primary?.resetsAt, now: now,
                         hint: snapshot.hasLocalData ? "Отправьте запрос в Codex." : "Войдите в аккаунт Codex.")
                LimitRow(title: "Неделя", used: CodexUsageMath.effectivePercent(limits?.secondary, now: now),
                         reset: limits?.secondary?.resetsAt, now: now)
                if let limits { credits(limits) }
            }
        }
        let period = snapshot.period(selectedPeriod)
        let totals = period.totals
        UsageBreakdown(
            total: totals.total, input: totals.freshInput, output: totals.output,
            cached: totals.cached, requests: totals.requests,
            detail: "Рассуждения · \(Format.compactTokens(totals.reasoning))",
            detailHelp: "Включены в выходные токены · \(totals.reasoning.formatted())",
            models: period.models.map { ModelUsage(name: $0.name, tokens: $0.tokens) },
            monthTotal: snapshot.month.totals.total,
            showMonth: { selectedPeriod = .month }
        ) {
            Picker("Период Codex", selection: $selectedPeriod) {
                ForEach(CodexPeriod.allCases) { Text($0.title).tag($0) }
            }
        }
        Divider()
        ActivityPanel(points: snapshot.daily, summary: snapshot.summary)
    }

    @ViewBuilder private func credits(_ limits: CodexRateLimits) -> some View {
        if limits.unlimitedCredits || (limits.hasCredits && limits.creditsBalance != nil) || limits.resetCredits > 0 {
            HStack {
                if limits.unlimitedCredits {
                    Text("Безлимитные кредиты")
                } else if limits.hasCredits, let balance = limits.creditsBalance {
                    Text("Кредиты  \(balance)")
                }
                Spacer(minLength: 2)
                if limits.resetCredits > 0 {
                    Text("Сбросы  \(limits.resetCredits)")
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
    }
}

private struct ActivityPanel: View {
    let points: [CodexDailyPoint]
    let summary: CodexAccountSummary
    @State private var hoveredID: String?

    var body: some View {
        let peak = max(points.map(\.tokens).max() ?? 0, 1)
        let hovered = points.first { $0.id == hoveredID }
        VStack(spacing: 9) {
            HStack {
                Text("Активность · 14 дней").font(.headline)
                Spacer()
                Group {
                    if let hovered {
                        Text("\(Format.dayLabelFormatter.string(from: hovered.date)) · \(Format.compactTokens(hovered.tokens))")
                    } else {
                        Text(summary.isAccountWide ? "Весь аккаунт" : "На этом Mac")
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
                        .help("\(Format.dayLabelFormatter.string(from: point.date)) · \(point.tokens.formatted())")
                        .accessibilityLabel("\(Format.dayLabelFormatter.string(from: point.date)) · \(point.tokens.formatted())")
                }
            }
            HStack {
                stat("За всё время", summary.lifetimeTokens.map(Format.compactTokens) ?? "—")
                stat("Пик за день", summary.peakDailyTokens.map(Format.compactTokens) ?? "—")
                stat("Дней подряд", summary.currentStreakDays.map(String.init) ?? "—")
                    .help("Рекорд · \(summary.longestStreakDays ?? 0) дн.")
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
