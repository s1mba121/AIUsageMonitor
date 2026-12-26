using System.Collections.Generic;
using System.Globalization;

namespace AIUsage.Desktop;

internal sealed class ClaudeProvider : UsageProvider
{
    private static readonly Brush Accent = new SolidColorBrush(Color.FromRgb(217, 119, 87));
    private readonly bool demo;
    private readonly ClaudeSessions sessions;
    private readonly ClaudeStatusline statusline;
    private ClaudeReadResult? local;
    private ClaudeBreakdown breakdown = ClaudeBreakdown.Zero;
    private ClaudeStatuslineState statuslineState = new(false, false, false, null);
    private ClaudeSetupError? statuslineError;
    private bool russian;
    private IProviderUiHost? host;
    private TextBlock? helpText, accountText, stateText, detailText, chainText, errorText;
    private Wpf.Ui.Controls.Button? toggleButton;

    public ClaudeProvider(bool demo)
    {
        this.demo = demo;
        if (demo)
        {
            var directory = Path.Combine(Path.GetTempPath(), "aiusage-claude-demo");
            sessions = new ClaudeSessions(directory, directory);
            statusline = new ClaudeStatusline(directory, directory);
        }
        else
        {
            var home = ClaudePaths.HomeDirectory();
            var config = ClaudePaths.ConfigDirectory(home);
            sessions = new ClaudeSessions(config, home);
            statusline = new ClaudeStatusline(config, home);
            statuslineState = statusline.ReadState();
        }
    }

    public override string Id => "claude";
    public override string Title => "Claude Code";
    public override Geometry Icon => (Geometry)Application.Current.FindResource("ClaudeIcon");

    private static string T(bool russian, string en, string ru) => russian ? ru : en;

    public override async Task<Usage?> ReadAsync(int days, bool demoMode, CancellationToken cancel)
    {
        if (demoMode)
        {
            var now = DateTimeOffset.Now;
            days = Math.Max(1, days);
            var start = DateOnly.FromDateTime(now.LocalDateTime.Date.AddDays(1 - days));
            var activity = Enumerable.Range(0, days).Select(i => new ActivityDay(
                start.AddDays(i), ((i * 4_260_000L + 8_000_000L) % 38_000_000L) + 1_000_000L)).ToArray();
            long total = activity.Sum(day => day.Tokens);
            long input = total * 13 / 100;
            long cacheWrite = total * 9 / 100;
            long cacheRead = total * 54 / 100;
            long output = total - input - cacheWrite - cacheRead;
            int requests = days * 58;
            var totals = new Totals([
                new("claude-sonnet-4-5", total * 3 / 4),
                new("claude-opus-4-1", total - total * 3 / 4)
            ], requests, null, total)
            { Daily = activity };
            var limits = new ClaudeLimits(
                new ClaudeRateWindow(61, now.AddHours(2)),
                new ClaudeRateWindow(43, now.AddDays(4)),
                new ClaudeSpendLimit(60, now.AddDays(12), 120, 200, "monthly"));
            local = new ClaudeReadResult([], new ClaudeStatuslineCache(limits, now, "claude-sonnet-4-5"),
                "alex@example.com");
            breakdown = new ClaudeBreakdown(input, cacheWrite, cacheRead, output, requests);
            var generic = new Limits(
                new Limit(61, now.AddHours(2)),
                new Limit(43, now.AddDays(4)),
                Plan: "Claude Code");
            return new Usage(generic, totals, Status.Demo, now);
        }

        statuslineState = statusline.ReadState();
        var data = await Task.Run(() => sessions.Read(cancel), cancel);
        var observed = DateTimeOffset.Now;
        var raw = data.Statusline?.RateLimits?.Current(observed) ?? new ClaudeLimits();
        var genericLimits = new Limits(
            raw.FiveHour is { } five ? new Limit(Math.Clamp(five.UsedPercent, 0, 100), five.ResetsAt) : null,
            raw.SevenDay is { } week ? new Limit(Math.Clamp(week.UsedPercent, 0, 100), week.ResetsAt) : null,
            Plan: "Claude Code");
        days = Math.Max(1, days);
        var startLocal = observed.LocalDateTime.Date.AddDays(1 - days);
        var from = new DateTimeOffset(startLocal, TimeZoneInfo.Local.GetUtcOffset(startLocal));
        var recent = data.Since(from);
        var period = ClaudeUsageMath.Aggregate(recent, from, observed);
        var daily = ClaudeUsageMath.Daily(recent, observed, days);
        breakdown = period.Breakdown;
        local = data;
        Totals? periodTotals = period.Breakdown.Requests > 0
            ? new Totals(period.Models, period.Breakdown.Requests, null, period.Breakdown.Total) { Daily = daily }
            : null;
        return new Usage(genericLimits, periodTotals, Status.Local, observed);
    }

    private ClaudeLimits VisibleClaudeLimits(DateTimeOffset now)
    {
        if (State.Status is Status.Loading or Status.Disconnected or Status.Failed or Status.Unauthorized) return new();
        if (State.Observed is { } observed && observed <= now.AddHours(-1)) return new();
        return local?.Statusline?.RateLimits?.Current(now) ?? new ClaudeLimits();
    }

    private static string SpendTitle(string? period, bool russian) => period?.ToLowerInvariant() switch
    {
        "daily" => T(russian, "Daily spend", "Дневной лимит"),
        "weekly" => T(russian, "Weekly spend", "Недельный лимит"),
        "monthly" => T(russian, "Monthly spend", "Месячный лимит"),
        _ => T(russian, "Spend limit", "Лимит расходов")
    };

    public override ProviderCardModel CreateCardModel(DateTimeOffset now, bool russian, bool demoMode)
    {
        var culture = CultureInfo.GetCultureInfo(russian ? "ru-RU" : "en-US");
        var limits = State.Visible(now);
        var claudeLimits = VisibleClaudeLimits(now);
        var gauges = new List<ProviderGaugeModel>();
        if (limits.Primary is Limit first)
            gauges.Add(new(T(russian, "5 hours", "5 часов"), first, Accent));
        if (limits.Weekly is Limit weekly)
            gauges.Add(new(T(russian, "Weekly", "Неделя"), weekly, Accent));
        if (claudeLimits.Spend is { } spend)
        {
            var title = SpendTitle(spend.Period, russian);
            if (spend.UsedUsd is double used && spend.LimitUsd is double cap)
                title += "  ·  $" + used.ToString("N2", culture) + " / $" + cap.ToString("N2", culture);
            else if (spend.UsedUsd is double spent)
                title += "  ·  $" + spent.ToString("N2", culture);
            gauges.Add(new(title, new Limit(spend.EffectivePercent(now), spend.ResetsAt), Accent));
        }

        var metrics = new List<ProviderMetricModel>();
        if (State.Totals != null)
        {
            metrics.Add(new(T(russian, "Input", "Входные"), breakdown.Input.ToString("N0", culture)));
            metrics.Add(new(T(russian, "Output", "Выходные"), breakdown.Output.ToString("N0", culture)));
            metrics.Add(new(T(russian, "Cache read", "Чтение кэша"), breakdown.CacheRead.ToString("N0", culture)));
            metrics.Add(new(T(russian, "Cache write", "Запись кэша"), breakdown.CacheWrite.ToString("N0", culture)));
        }

        var state = State.Status switch
        {
            Status.Loading => T(russian, "Checking…", "Проверка…"),
            Status.Disconnected => T(russian, "Offline", "Не подключён"),
            Status.Unauthorized => T(russian, "Sign in", "Нужен вход"),
            Status.Failed => T(russian, "Unavailable", "Недоступно"),
            Status.Local => T(russian, "Local", "Локально"),
            Status.Demo => T(russian, "Demo", "Демо"),
            Status.Cached => T(russian, "Saved", "Из кэша"),
            _ => T(russian, "Local", "Локально")
        };
        var hasData = local?.Records.Length > 0;
        var hint = State.Status switch
        {
            Status.Loading => "",
            Status.Failed => T(russian, "Couldn't read local Claude Code data. Check file access and refresh.",
                "Не удалось прочитать локальные данные Claude Code. Проверьте доступ и обновите."),
            Status.Disconnected => T(russian, "Open Claude Code and refresh to load local usage.",
                "Откройте Claude Code и обновите данные."),
            _ when limits.Empty && claudeLimits.Empty => hasData || demoMode
                ? T(russian, "Enable the status line bridge in Accounts to see 5-hour and weekly limits.",
                    "Включите мост строки состояния в «Аккаунтах», чтобы видеть лимиты 5 часов и недели.")
                : T(russian, "No Claude Code transcripts found yet. Send a request in Claude Code.",
                    "Локальные диалоги Claude Code пока не найдены. Отправьте запрос в Claude Code."),
            _ => local?.Statusline?.CapturedAt is DateTimeOffset captured
                ? T(russian, "Limits captured at ", "Лимиты получены в ")
                    + captured.ToLocalTime().ToString("HH:mm")
                : ""
        };
        var plan = State.Status == Status.Demo
            ? local?.Email ?? ""
            : !string.IsNullOrWhiteSpace(local?.Email)
                ? local!.Email
                : State.Status == Status.Local ? T(russian, "Local history", "Локальная история") : "";
        var showSetup = State.Status == Status.Local && limits.Empty && claudeLimits.Empty;
        return new ProviderCardModel(Id, Title, Icon, plan, gauges, metrics, state,
            ProviderPalette.Signal(State.Status), hint, showSetup,
            T(russian, "Set up Claude Code", "Настроить Claude Code"), State.Totals, Accent);
    }

    public override TaskbarEntry? CreateTaskbarEntry(DateTimeOffset now, bool russian, bool remaining, bool demoMode)
    {
        var limits = State.Visible(now);
        string? primary = limits.Primary == null ? null : TaskbarReadout.Percent(limits.Primary, "F0", russian, remaining);
        string? weekly = limits.Weekly == null ? null : TaskbarReadout.Percent(limits.Weekly, "F0", russian, remaining);
        var text = (primary, weekly) switch
        {
            (not null, not null) => $"{primary} · {weekly}",
            (null, not null) => (russian ? "нед " : "wk ") + weekly,
            _ => primary ?? "—"
        };
        var shortLabel = russian ? "5 ч" : "5h";
        var weekLabel = russian ? "нед." : "week";
        var hint = $"Claude Code {shortLabel} {TaskbarReadout.Percent(limits.Primary, "0.#", russian, remaining)} / "
            + $"{weekLabel} {TaskbarReadout.Percent(limits.Weekly, "0.#", russian, remaining)}";
        var values = new[] { limits.Primary?.Used, limits.Weekly?.Used }
            .Where(x => x.HasValue).Select(x => x!.Value).ToArray();
        double? peak = values.Length == 0 ? null : values.Max();
        return new TaskbarEntry(Id, text, hint, peak);
    }

    public override IEnumerable<(string Kind, string Name)> MeterKinds(bool russian) =>
        base.MeterKinds(russian).Append(("spend", russian ? "расходы" : "spend"));

    public override Limit? MeterLimit(string kind, DateTimeOffset now) =>
        kind != "spend" ? base.MeterLimit(kind, now)
        : VisibleClaudeLimits(now).Spend is { } spend ? new Limit(spend.EffectivePercent(now), spend.ResetsAt) : null;

    public override string TaskbarDescription(bool russian) =>
        T(russian, "Claude Code · 5 hours and week", "Claude Code · 5 часов и неделя");

    public override IEnumerable<ProviderAlert> Alerts(DateTimeOffset now, bool russian)
    {
        var limits = State.Visible(now);
        yield return new ProviderAlert("claude.primary",
            "Claude Code " + T(russian, "5h", "5 ч"), limits.Primary);
        yield return new ProviderAlert("claude.secondary",
            "Claude Code " + T(russian, "week", "нед."), limits.Weekly);
        if (VisibleClaudeLimits(now).Spend is { } spend)
            yield return new ProviderAlert("claude.spend", "Claude Code " + SpendTitle(spend.Period, russian),
                new Limit(spend.EffectivePercent(now), spend.ResetsAt));
    }

    public override string? OverviewSummary(bool russian, bool demoMode) =>
        State.Status is Status.Local or Status.Cached ? "Claude Code" : null;

    public override FrameworkElement? CreateAccountView(IProviderUiHost uiHost)
    {
        host = uiHost;
        var card = new Border
        {
            Style = (Style)Application.Current.FindResource("Card"),
            Margin = new Thickness(6, 8, 6, 4)
        };
        var panel = new StackPanel();
        var header = new StackPanel { Orientation = Orientation.Horizontal };
        var logo = new System.Windows.Shapes.Path
        {
            Data = Icon,
            Width = 18,
            Height = 18,
            Stretch = Stretch.Uniform,
            Margin = new Thickness(0, 0, 8, 0)
        };
        logo.SetResourceReference(System.Windows.Shapes.Shape.FillProperty, "TextFillColorPrimaryBrush");
        header.Children.Add(logo);
        header.Children.Add(new TextBlock { Text = Title, FontWeight = FontWeights.SemiBold, FontSize = 16 });
        panel.Children.Add(header);
        panel.Children.Add(helpText = new TextBlock
        {
            Style = (Style)Application.Current.FindResource("Muted"),
            TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 6, 0, 10)
        });
        panel.Children.Add(accountText = new TextBlock
        {
            FontWeight = FontWeights.SemiBold,
            TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 0, 0, 10)
        });
        panel.Children.Add(stateText = new TextBlock
        {
            FontWeight = FontWeights.SemiBold,
            TextWrapping = TextWrapping.Wrap
        });
        panel.Children.Add(detailText = new TextBlock
        {
            Style = (Style)Application.Current.FindResource("Muted"),
            TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 4, 0, 0)
        });
        panel.Children.Add(chainText = new TextBlock
        {
            Style = (Style)Application.Current.FindResource("Muted"),
            TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 4, 0, 0)
        });
        panel.Children.Add(errorText = new TextBlock
        {
            Foreground = Brushes.IndianRed,
            TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 6, 0, 0),
            Visibility = Visibility.Collapsed
        });
        toggleButton = new Wpf.Ui.Controls.Button
        {
            Margin = new Thickness(0, 10, 0, 0),
            HorizontalAlignment = HorizontalAlignment.Left
        };
        toggleButton.Click += ToggleStatusline;
        panel.Children.Add(toggleButton);
        card.Child = panel;
        return card;
    }

    public override void UpdateAccountView(bool russian, bool demoMode)
    {
        this.russian = russian;
        if (helpText == null || accountText == null || stateText == null || detailText == null ||
            chainText == null || errorText == null || toggleButton == null) return;
        if (!demoMode) statuslineState = statusline.ReadState();
        helpText.Text = T(russian,
            "Uses local Claude Code transcripts and a status line bridge. AI Usage never reads OAuth credentials.",
            "Использует локальные диалоги Claude Code и мост строки состояния. AI Usage не читает OAuth-данные.");
        accountText.Text = demoMode
            ? T(russian, "Sample data", "Примеры данных")
            : string.IsNullOrWhiteSpace(local?.Email)
                ? T(russian, "Local Claude Code data", "Локальные данные Claude Code")
                : local!.Email;
        detailText.Text = T(russian,
            "The bridge copies local rate limits into a local cache. Existing status line commands are preserved and chained.",
            "Мост сохраняет локальные лимиты в локальный кэш. Существующие команды строки состояния сохраняются и вызываются следом.");
        if (demoMode)
        {
            stateText.Text = T(russian, "Status line setup is disabled in demo mode.",
                "Настройка строки состояния отключена в деморежиме.");
            chainText.Visibility = errorText.Visibility = Visibility.Collapsed;
            toggleButton.Content = T(russian, "Enable", "Включить");
            toggleButton.IsEnabled = false;
            return;
        }

        var state = statuslineState;
        var status = state.Installed
            ? T(russian, "Status line bridge is on", "Мост строки состояния включён")
            : T(russian, "Status line bridge is off", "Мост строки состояния выключен");
        if (state.CacheUpdatedAt is DateTimeOffset captured)
            status += " · " + T(russian, "Captured ", "Получено ") + captured.ToLocalTime().ToString("HH:mm");
        stateText.Text = status;
        toggleButton.Content = state.Installed
            ? T(russian, "Disable", "Отключить")
            : T(russian, "Enable", "Включить");
        toggleButton.IsEnabled = host?.IsRefreshing != true;
        chainText.Text = T(russian,
            "Your previous status line command is kept and chained.",
            "Предыдущая команда строки состояния сохранена и вызывается следом.");
        chainText.Visibility = state.Installed && state.HasPreviousCommand ? Visibility.Visible : Visibility.Collapsed;
        if (statuslineError is ClaudeSetupError error)
        {
            errorText.Text = error switch
            {
                ClaudeSetupError.InvalidSettings => T(russian,
                    "~/.claude/settings.json isn't valid JSON. Fix it and retry.",
                    "Файл ~/.claude/settings.json содержит некорректный JSON. Исправьте его и повторите."),
                ClaudeSetupError.UnsupportedStatusLine => T(russian,
                    "settings.json uses a statusLine format that can't be updated automatically.",
                    "В settings.json используется формат statusLine, который нельзя обновить автоматически."),
                _ => T(russian,
                    "Couldn't update Claude Code status line settings.",
                    "Не удалось обновить настройки строки состояния Claude Code.")
            };
            errorText.Visibility = Visibility.Visible;
        }
        else
        {
            errorText.Text = "";
            errorText.Visibility = Visibility.Collapsed;
        }
    }

    private void ToggleStatusline(object sender, RoutedEventArgs e)
    {
        if (demo || host?.IsRefreshing == true) return;
        var current = statusline.ReadState();
        var action = current.Installed ? statusline.Disable() : statusline.Enable();
        statuslineState = action.State;
        statuslineError = action.Error;
        UpdateAccountView(russian, false);
        host?.ProviderChanged(Id);
        if (action.Success) host?.RefreshRequested();
    }

    public override void FocusAccountView() => toggleButton?.Focus();
}