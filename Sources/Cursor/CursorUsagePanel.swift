import SwiftUI
import AppKit

struct CursorUsagePanel: View {
    @ObservedObject var store: CursorUsageStore
    @State private var selectedPeriod: CursorPeriod =
        ProcessInfo.processInfo.environment["CURSOR_USAGE_PERIOD"] == "monthly" ? .monthly : .weekly

    private var snapshot: CursorSnapshot? { store.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            if let snapshot {
                VStack(alignment: .leading, spacing: 12) {
                    hero(snapshot)
                    tokensCard(snapshot)
                    modelsCard(snapshot)
                    if let error = store.errorMessage {
                        ErrorBanner(text: error, retry: { store.refresh() })
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
                footer(snapshot)
            } else if let error = store.errorMessage {
                EmptyErrorState(
                    icon: "key.slash",
                    title: "Не получилось прочитать данные Cursor",
                    message: error,
                    retry: { store.refresh() }
                )
            } else {
                LoadingState(
                    title: "Читаю данные Cursor…",
                    subtitle: "При первом запуске macOS спросит доступ к Keychain"
                )
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(SourceTab.cursor.gradient)
                Image(systemName: "cursorarrow.rays")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1) {
                Text("Cursor / Grok")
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
        guard let snapshot else { return "Недельный пул Grok + токены Cursor" }
        if snapshot.email.isEmpty { return snapshot.planName }
        return "\(snapshot.planName) · \(snapshot.email)"
    }

    // MARK: - Hero

    private func hero(_ snapshot: CursorSnapshot) -> some View {
        HStack(spacing: 16) {
            ProgressRing(percent: snapshot.percent, color: UsageStatus.color(snapshot.percent))
                .frame(width: 94, height: 94)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("Недельный пул Grok")
                        .font(.system(size: 12, weight: .semibold))
                        .help("Общий недельный лимит Grok и Cursor. Токены ниже — только запросы Cursor.")
                    if !snapshot.hasAvailableUsage {
                        Text("лимит")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.red.opacity(0.15), in: Capsule())
                            .foregroundStyle(.red)
                    }
                }

                Text("Сброс через \(Format.countdown(to: snapshot.resetAt))")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)

                Text(Format.resetFormatter.string(from: snapshot.resetAt))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)

                HStack(spacing: 4) {
                    Circle()
                        .fill(UsageStatus.color(snapshot.percent).opacity(0.9))
                        .frame(width: 5, height: 5)
                    Text(UsageStatus.text(snapshot.percent))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(CardBackground())
    }

    // MARK: - Tokens

    private func tokensCard(_ snapshot: CursorSnapshot) -> some View {
        let period = snapshot.period(selectedPeriod)
        let totals = period.totals

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("ТОКЕНЫ CURSOR")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.7)
                        .foregroundStyle(.tertiary)
                        .help("Реальные токены запросов Cursor за выбранный период")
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
                    value: totals.input,
                    color: Color(red: 0.30, green: 0.56, blue: 0.98),
                    help: "Входные токены Cursor"
                )
                TokenTile(
                    label: "Выход",
                    value: totals.output,
                    color: Color(red: 0.22, green: 0.76, blue: 0.55),
                    help: "Выходные токены Cursor"
                )
                TokenTile(
                    label: "Кэш",
                    value: totals.cacheRead,
                    color: Color(red: 0.65, green: 0.44, blue: 0.96),
                    help: "Входные токены, прочитанные из кэша"
                )
            }

            HStack(spacing: 12) {
                Label("\(period.requests) запросов", systemImage: "arrow.up.arrow.down")
                Spacer()
                Text("≈ \(Format.dollars(cents: totals.costCents))")
                    .help("Оценка стоимости по тарифам моделей, которую показывает Cursor")
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)

            if selectedPeriod == .weekly, totals.total == 0, snapshot.monthly.totals.total > 0 {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        selectedPeriod = .monthly
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("За 30 дней: \(Format.compactTokens(snapshot.monthly.totals.total))")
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
            ForEach(CursorPeriod.allCases) { period in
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
            }
        }
        .padding(2)
        .background(Color.primary.opacity(0.05), in: Capsule())
    }

    // MARK: - Models

    private func modelsCard(_ snapshot: CursorSnapshot) -> some View {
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
                    Text("За этот период Cursor не тратил токены")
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

    // MARK: - Footer

    private func footer(_ snapshot: CursorSnapshot) -> some View {
        PopoverFooter(
            isHealthy: store.errorMessage == nil,
            updatedAt: snapshot.updatedAt,
            detail: nil,
            linkTitle: "Дашборд",
            linkURL: URL(string: "https://cursor.com/dashboard")!
        )
    }
}
