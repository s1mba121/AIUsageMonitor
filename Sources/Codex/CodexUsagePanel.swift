import SwiftUI

struct CodexUsagePanel: View {
    let snapshot: CodexSnapshot
    @Binding var selectedPeriod: CodexPeriod

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let now = Date()
            let limits = snapshot.rateLimits
            LimitCard(
                source: .codex, plan: snapshot.planName, email: snapshot.email,
                title: "Лимит на 5 часов",
                percent: CodexUsageMath.effectivePercent(limits?.primary, now: now),
                reset: limits?.primary?.resetsAt, now: now,
                missingHint: snapshot.hasLocalData ? "Отправьте запрос в Codex." : "Войдите в аккаунт Codex."
            ) {
                weeklyLimit(limits?.secondary, now: now)
                if let limits {
                    credits(limits)
                }
            }
        }
        let period = snapshot.period(selectedPeriod)
        let totals = period.totals
        UsageBreakdown(
            source: .codex, total: totals.total, input: totals.freshInput, output: totals.output,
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
        ActivityPanel(points: snapshot.daily, summary: snapshot.summary)
    }

    private func weeklyLimit(_ window: CodexRateWindow?, now: Date) -> some View {
        let used = CodexUsageMath.effectivePercent(window, now: now)
        return VStack(spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Неделя").fontWeight(.semibold)
                Spacer(minLength: 0)
                if let used, let window {
                    Text(Format.resetLabel(window.resetsAt, now: now))
                        .foregroundStyle(.white.opacity(0.76))
                        .help(Format.resetFormatter.string(from: window.resetsAt))
                    Text(Format.percent(used))
                        .fontWeight(.bold)
                        .foregroundStyle(SourceTab.codex.limitColor(used))
                        .accessibilityLabel("Занято \(Format.percent(used))")
                } else {
                    Text(window == nil ? "Нет данных" : "Период завершён")
                        .foregroundStyle(.white.opacity(0.76))
                }
            }
            .font(.system(size: 12))
            if let used {
                GeometryReader { proxy in
                    Capsule().fill(.white.opacity(0.14))
                        .overlay(alignment: .leading) {
                            Capsule().fill(SourceTab.codex.limitColor(used))
                                .frame(width: proxy.size.width * used / 100)
                        }
                }
                .frame(height: 6)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func credits(_ limits: CodexRateLimits) -> some View {
        if limits.unlimitedCredits || (limits.hasCredits && limits.creditsBalance != nil) || limits.resetCredits > 0 {
            HStack {
                if limits.unlimitedCredits {
                    Label("Безлимитные кредиты", systemImage: "infinity")
                } else if limits.hasCredits, let balance = limits.creditsBalance {
                    Label("Кредиты · \(balance)", systemImage: "creditcard")
                }
                Spacer(minLength: 2)
                if limits.resetCredits > 0 {
                    Label("Сбросы · \(limits.resetCredits)", systemImage: "arrow.counterclockwise")
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.80))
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
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(SourceTab.codex.accent.opacity(active ? 1 : 0.42))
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
        .panelStyle()
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 12)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
