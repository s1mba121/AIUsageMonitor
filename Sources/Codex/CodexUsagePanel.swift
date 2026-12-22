import SwiftUI
import AppKit

struct CodexUsagePanel: View {
    @ObservedObject var store: CodexUsageStore
    @State private var selectedPeriod: CodexPeriod = {
        switch ProcessInfo.processInfo.environment["CODEX_USAGE_PERIOD"] {
        case "5h", "fiveHours": return .fiveHours
        case "month", "30d": return .month
        default: return .week
        }
    }()

    private var snapshot: CodexSnapshot? { store.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            if let snapshot {
                VStack(alignment: .leading, spacing: 10) {
                    hero(snapshot)
                    tokensCard(snapshot)
                    modelsCard(snapshot)
                    activityCard(snapshot)
                    if let warning = store.warningMessage {
                        ErrorBanner(text: warning, retry: { store.refresh() })
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
                footer(snapshot)
            } else if let error = store.errorMessage {
                EmptyErrorState(
                    icon: "exclamationmark.triangle",
                    title: "Не получилось прочитать данные Codex",
                    message: error,
                    retry: { store.refresh() }
                )
            } else {
                LoadingState(
                    title: "Читаю сессии Codex…",
                    subtitle: "Токены берутся из ~/.codex/sessions, лимиты — из API Codex"
                )
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(SourceTab.codex.gradient)
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1) {
                Text("ChatGPT Codex")
                    .font(.system(size: 13.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 12)
    }

    private var subtitle: String {
        guard let snapshot else { return "Лимиты и токены Codex" }
        if snapshot.email.isEmpty { return snapshot.planName }
        return "\(snapshot.planName) · \(snapshot.email)"
    }

    // MARK: - Limits hero

    private func hero(_ snapshot: CodexSnapshot) -> some View {
        let now = Date()
        let limits = snapshot.rateLimits
        let primary = limits?.primary
        let primaryPercent = CodexUsageMath.effectivePercent(primary, now: now)
        let primaryExpired = CodexUsageMath.isExpired(primary, now: now)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                ProgressRing(
                    percent: primaryPercent,
                    color: primaryExpired ? .secondary : UsageStatus.color(primaryPercent ?? 0)
                )
                .frame(width: 94, height: 94)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("Лимит 5 часов")
                            .font(.system(size: 12, weight: .semibold))
                            .help("Основное окно лимита Codex — 5 часов")
                        if let primaryPercent, !primaryExpired, primaryPercent >= 100 {
                            Text("лимит")
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.red.opacity(0.15), in: Capsule())
                                .foregroundStyle(.red)
                        }
                    }

                    if let primary, !primaryExpired {
                        Text("Сброс через \(Format.countdown(to: primary.resetsAt, now: now))")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(Format.resetFormatter.string(from: primary.resetsAt))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                        statusLine(primaryPercent ?? 0)
                    } else if primaryExpired {
                        Text("Окно истекло")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text("Обновится при следующем запросе в Codex")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.secondary.opacity(0.5))
                                .frame(width: 5, height: 5)
                            Text("Ожидает запроса")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 2)
                    } else {
                        Text("Нет данных о лимите")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(snapshot.hasLocalData
                             ? "Отправьте запрос в Codex, чтобы увидеть лимит"
                             : "Запустите Codex и войдите в аккаунт")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(Color.primary.opacity(0.06))
                .frame(height: 1)

            weeklyRow(limits?.secondary, now: now)

            if let limits, limits.unlimitedCredits || limits.hasCredits || limits.resetCredits > 0 {
                creditsRow(limits)
            }
        }
        .padding(14)
        .background(CardBackground())
    }

    private func statusLine(_ percent: Double) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(UsageStatus.color(percent).opacity(0.9))
                .frame(width: 5, height: 5)
            Text(UsageStatus.text(percent))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func weeklyRow(_ window: CodexRateWindow?, now: Date) -> some View {
        if let window {
            let expired = window.resetsAt <= now
            let percent = expired ? 0 : min(max(window.usedPercent, 0), 100)
            let color = expired ? Color.secondary.opacity(0.45) : UsageStatus.color(percent)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Недельный лимит")
                        .font(.system(size: 12, weight: .semibold))
                        .help("Недельный лимит Codex")
                    Spacer()
                    Text(expired ? "—" : Format.percent(percent))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(expired ? Color.secondary : color)
                }

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [color.opacity(0.55), color],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(percent > 0 ? 3 : 0, geometry.size.width * percent / 100))
                    }
                }
                .frame(height: 5)

                HStack(spacing: 4) {
                    if expired {
                        Text("Окно истекло · обновится при следующем запросе")
                    } else {
                        Text("Сброс через \(Format.countdown(to: window.resetsAt, now: now))")
                        Text("· \(Format.resetFormatter.string(from: window.resetsAt))")
                            .foregroundStyle(.tertiary)
                    }
                    Spacer(minLength: 4)
                    if !expired {
                        Text(UsageStatus.text(percent))
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            }
        } else {
            HStack {
                Text("Недельный лимит")
                    .font(.system(size: 12, weight: .semibold))
                    .help("Недельный лимит Codex")
                Spacer()
                Text("—")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func creditsRow(_ limits: CodexRateLimits) -> some View {
        HStack(spacing: 12) {
            if limits.unlimitedCredits {
                Label("Кредиты без лимита", systemImage: "infinity")
            } else if limits.hasCredits, let balance = limits.creditsBalance {
                Label("Кредиты: \(balance)", systemImage: "creditcard")
            }
            if limits.resetCredits > 0 {
                Label("Сбросов лимита: \(limits.resetCredits)", systemImage: "arrow.counterclockwise")
            }
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
    }

    // MARK: - Tokens

    private func tokensCard(_ snapshot: CodexSnapshot) -> some View {
        let period = snapshot.period(selectedPeriod)
        let totals = period.totals

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("ТОКЕНЫ CODEX")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.7)
                        .foregroundStyle(.tertiary)
                        .help("Реальные токены запросов Codex за выбранный период")
                    Text(Format.compactTokens(totals.total))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                Spacer()
                periodPicker
            }

            HStack(spacing: 8) {
                TokenTile(
                    label: "Вход",
                    value: totals.freshInput,
                    color: Color(red: 0.30, green: 0.56, blue: 0.98),
                    help: "Новые входные токены без кэша"
                )
                TokenTile(
                    label: "Выход",
                    value: totals.output,
                    color: Color(red: 0.22, green: 0.76, blue: 0.55),
                    help: "Токены ответа, включая рассуждения"
                )
                TokenTile(
                    label: "Кэш",
                    value: totals.cached,
                    color: Color(red: 0.65, green: 0.44, blue: 0.96),
                    help: "Входные токены, прочитанные из кэша"
                )
            }

            HStack(spacing: 12) {
                Label("\(totals.requests) запросов", systemImage: "arrow.up.arrow.down")
                Spacer()
                Text("Рассуждения: \(Format.compactTokens(totals.reasoning))")
                    .help("Токены рассуждений внутри ответа")
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)

            if selectedPeriod != .month, totals.total == 0, snapshot.month.totals.total > 0 {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        selectedPeriod = .month
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("За 30 дней: \(Format.compactTokens(snapshot.month.totals.total))")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 10, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
            }
        }
        .padding(14)
        .background(CardBackground())
    }

    private var periodPicker: some View {
        HStack(spacing: 1) {
            ForEach(CodexPeriod.allCases) { period in
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        selectedPeriod = period
                    }
                } label: {
                    Text(period.rawValue)
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(
                            selectedPeriod == period ? Color.primary.opacity(0.10) : Color.clear,
                            in: Capsule()
                        )
                        .foregroundStyle(selectedPeriod == period ? Color.primary : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(period.title)
            }
        }
        .padding(2)
        .background(Color.primary.opacity(0.05), in: Capsule())
    }

    // MARK: - Models

    private func modelsCard(_ snapshot: CodexSnapshot) -> some View {
        let period = snapshot.period(selectedPeriod)
        let models = period.models
        let maxTokens = max(models.first?.tokens ?? 1, 1)

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("ПО МОДЕЛЯМ")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(.tertiary)
                Spacer()
                if !models.isEmpty {
                    Text("\(models.count)")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
            }

            if models.isEmpty {
                HStack(spacing: 7) {
                    Image(systemName: "moon.zzz")
                        .font(.system(size: 11))
                    Text("За этот период Codex не тратил токены")
                        .font(.system(size: 11))
                }
                .foregroundStyle(.secondary)
                .padding(.vertical, 3)
            } else {
                ForEach(models.prefix(5)) { model in
                    HStack(spacing: 8) {
                        Text(model.name)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(Format.compactTokens(model.tokens))
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        ModelBar(fraction: Double(model.tokens) / Double(maxTokens))
                            .frame(width: 50, height: 4)
                    }
                }
                if models.count > 5 {
                    Text("+\(models.count - 5) ещё")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(14)
        .background(CardBackground())
    }

    // MARK: - Activity

    private func activityCard(_ snapshot: CodexSnapshot) -> some View {
        let summary = snapshot.summary
        let maxTokens = max(snapshot.daily.map(\.tokens).max() ?? 1, 1)
        let todayKey = Format.dayKey(Date())

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("АКТИВНОСТЬ · 14 ДНЕЙ")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(.tertiary)
                Spacer()
                Text(summary.isAccountWide ? "аккаунт" : "локально")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .help(summary.isAccountWide
                          ? "Сводка из API Codex по всем устройствам"
                          : "Сводка по локальным сессиям Codex")
            }

            HStack(alignment: .bottom, spacing: 3) {
                ForEach(snapshot.daily) { point in
                    let fraction = Double(point.tokens) / Double(maxTokens)
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(point.id == todayKey ? Color.accentColor : Color.accentColor.opacity(0.38))
                        .frame(maxWidth: .infinity)
                        .frame(height: point.tokens > 0 ? max(4, 30 * fraction) : 2)
                        .opacity(point.tokens > 0 ? 1 : 0.25)
                        .help("\(Format.dayLabelFormatter.string(from: point.date)) · \(Format.compactTokens(point.tokens))")
                }
            }
            .frame(height: 30, alignment: .bottom)

            HStack(spacing: 0) {
                activityStat(
                    "Всего",
                    value: Format.compactTokens(summary.lifetimeTokens ?? 0),
                    help: "Токены за всё время"
                )
                activityStat(
                    "Пик дня",
                    value: Format.compactTokens(summary.peakDailyTokens ?? 0),
                    help: "Максимум токенов за один день"
                )
                activityStat(
                    "Серия",
                    value: "\(summary.currentStreakDays ?? 0) дн",
                    help: "Дней подряд с запросами · рекорд \(summary.longestStreakDays ?? 0) дн"
                )
            }
        }
        .padding(14)
        .background(CardBackground())
    }

    private func activityStat(_ label: String, value: String, help: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(help)
    }

    // MARK: - Footer

    private func footer(_ snapshot: CodexSnapshot) -> some View {
        PopoverFooter(
            isHealthy: store.warningMessage == nil,
            updatedAt: snapshot.updatedAt,
            detail: snapshot.limitsAreLive ? "API" : "локально",
            linkTitle: "Лимиты",
            linkURL: URL(string: "https://chatgpt.com/settings/usage")!
        )
    }
}
