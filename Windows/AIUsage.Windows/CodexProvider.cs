using System.Collections.Generic;
using System.ComponentModel;
using System.Globalization;
using System.Text.Json;

namespace AIUsage.Desktop;

internal sealed class CodexProvider : UsageProvider
{
    private readonly Sessions sessions = new(Environment.GetEnvironmentVariable("CODEX_HOME") ??
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".codex"));
    private IProviderUiHost? host;
    private TextBlock? helpText, sourceText;
    private Wpf.Ui.Controls.Button? retryButton;

    public override string Id => "codex";
    public override string Title => "Codex";
    public override Geometry Icon => (Geometry)Application.Current.FindResource("CodexIcon");

    private static string T(bool russian, string en, string ru) => russian ? ru : en;

    public override async Task<Usage?> ReadAsync(int days, bool demo, CancellationToken cancel)
    {
        if (demo)
        {
            var now = DateTimeOffset.Now;
            var activity = Enumerable.Range(0, days).Select(i => new ActivityDay(
                DateOnly.FromDateTime(now.LocalDateTime.AddDays(i + 1 - days)), (i * 19753 + 8400) % 72000)).ToArray();
            var totals = new Totals([new("GPT-5", activity.Sum(x => x.Tokens))]) { Daily = activity };
            return new Usage(new Limits(new Limit(64, now.AddHours(2)), new Limit(32, now.AddDays(4)), "Plus"),
                totals, Status.Demo);
        }
        var local = Task.Run(() => sessions.Read(DateTimeOffset.UtcNow, days, cancel), cancel);
        Limits? live = null;
        bool failed = false;
        bool fromDesktop = false;
        try
        {
            var localData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            var executables = CodexDesktop.Executables(localData, CodexPackage.InstalledPath());
            (live, fromDesktop) = await CodexClient.LiveAsync(cancel, executables);
        }
        catch (OperationCanceledException) when (cancel.IsCancellationRequested) { throw; }
        catch (Exception ex) when (ex is IOException or InvalidOperationException or Win32Exception
            or JsonException or OperationCanceledException or UnauthorizedAccessException) { failed = true; }
        Usage data;
        try { data = await local; }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { data = Usage.Missing(Status.Failed); }
        if (live is { Empty: false })
            return new Usage(live, data.Totals, Status.Live, DateTimeOffset.UtcNow) { FromDesktop = fromDesktop };
        return failed && data.Status == Status.Disconnected ? Usage.Missing(Status.Failed) : data;
    }

    public override ProviderCardModel CreateCardModel(DateTimeOffset now, bool russian, bool demo)
    {
        var culture = CultureInfo.GetCultureInfo(russian ? "ru-RU" : "en-US");
        var limits = State.Visible(now);
        var plan = limits.Plan ?? "";
        if (limits.Credits is string balance)
            plan += T(russian, "  ·  Credits ", "  ·  Кредиты ") + balance;
        var gauges = new List<ProviderGaugeModel>();
        if (limits.Primary is Limit first)
            gauges.Add(new(T(russian, "5 hours", "5 часов"), first, ProviderPalette.Teal));
        if (limits.Weekly is Limit weekly)
            gauges.Add(new(T(russian, "Weekly", "Неделя"), weekly, ProviderPalette.Teal));
        var state = State.Status switch
        {
            Status.Loading => T(russian, "Checking…", "Проверка…"),
            Status.Disconnected => T(russian, "Offline", "Не подключён"),
            Status.Unauthorized => T(russian, "Sign in", "Нужен вход"),
            Status.Failed => T(russian, "Unavailable", "Недоступно"),
            Status.Local => T(russian, "Local", "Локально"),
            Status.Demo => T(russian, "Demo", "Демо"),
            Status.Cached => T(russian, "Saved", "Из кэша"),
            _ => State.FromDesktop ? "Desktop" : "CLI"
        };
        var hint = State.Status switch
        {
            Status.Loading => "",
            Status.Disconnected => T(russian, "Sign in to Codex Desktop, start a session, then refresh.",
                "Войдите в Codex Desktop, начните сеанс и обновите данные."),
            Status.Unauthorized => T(russian, "Sign in again in Codex Desktop, then refresh.",
                "Войдите снова в Codex Desktop и обновите данные."),
            Status.Failed => T(russian, "Check your connection and sign-in in Codex.", "Проверьте соединение и вход в Codex."),
            Status.Local when limits.Empty => T(russian, "Local history only. Open Codex and refresh to check limits.",
                "Доступна только история. Откройте Codex и обновите данные."),
            Status.Local => T(russian, "Local session at ", "Локальная сессия в ")
                + State.Observed?.ToLocalTime().ToString("HH:mm"),
            Status.Cached when limits.Empty => T(russian, "Offline. Limits expired.", "Нет связи. Лимиты устарели."),
            Status.Cached => T(russian, "Offline. Last update at ", "Нет связи. Последнее обновление в ")
                + State.Observed?.ToLocalTime().ToString("HH:mm"),
            _ when limits.Empty => T(russian, "Waiting for new limits.", "Ожидаем новые лимиты."),
            _ => ""
        };
        var showSetup = State.Status is Status.Disconnected or Status.Unauthorized or Status.Failed;
        return new ProviderCardModel(Id, Title, Icon, plan,
            gauges, [], state, ProviderPalette.Signal(State.Status), hint, showSetup,
            T(russian, "Check connection", "Проверить подключение"), State.Totals, ProviderPalette.Teal);
    }

    public override TaskbarEntry? CreateTaskbarEntry(DateTimeOffset now, bool russian, bool remaining, bool demo)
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
        var hint = $"Codex {shortLabel} {TaskbarReadout.Percent(limits.Primary, "0.#", russian, remaining)} / "
            + $"{weekLabel} {TaskbarReadout.Percent(limits.Weekly, "0.#", russian, remaining)}";
        var values = new[] { limits.Primary?.Used, limits.Weekly?.Used }.Where(x => x.HasValue).Select(x => x!.Value).ToArray();
        double? peak = values.Length == 0 ? null : values.Max();
        return new TaskbarEntry(Id, text, hint, peak);
    }

    public override string TaskbarDescription(bool russian) =>
        T(russian, "Codex · 5 hours and week", "Codex · 5 часов и неделя");

    public override IEnumerable<ProviderAlert> Alerts(DateTimeOffset now, bool russian)
    {
        var limits = State.Visible(now);
        yield return new ProviderAlert("codex.primary",
            "Codex " + T(russian, "5h", "5 ч"), limits.Primary);
        yield return new ProviderAlert("codex.secondary",
            "Codex " + T(russian, "week", "нед."), limits.Weekly);
    }

    public override string? OverviewSummary(bool russian, bool demo) => State.Status == Status.Live
        ? State.FromDesktop ? "Codex Desktop" : "Codex CLI" : null;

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
            Width = 18, Height = 18, Stretch = Stretch.Uniform, Margin = new Thickness(0, 0, 8, 0)
        };
        logo.SetResourceReference(System.Windows.Shapes.Shape.FillProperty, "TextFillColorPrimaryBrush");
        header.Children.Add(logo);
        header.Children.Add(new TextBlock { Text = Title, FontWeight = FontWeights.SemiBold, FontSize = 16 });
        panel.Children.Add(header);
        panel.Children.Add(helpText = new TextBlock
        {
            Style = (Style)Application.Current.FindResource("Muted"), Margin = new Thickness(0, 8, 0, 12)
        });
        panel.Children.Add(sourceText = new TextBlock { TextWrapping = TextWrapping.Wrap, FontWeight = FontWeights.SemiBold });
        retryButton = new Wpf.Ui.Controls.Button { Margin = new Thickness(0, 14, 0, 0) };
        retryButton.Click += (_, _) => host?.RefreshRequested();
        panel.Children.Add(retryButton);
        card.Child = panel;
        return card;
    }

    public override void UpdateAccountView(bool russian, bool demo)
    {
        if (helpText == null || sourceText == null || retryButton == null) return;
        helpText.Text = T(russian,
            "Sign in to Codex Desktop, then refresh AI Usage. The desktop app is detected automatically. Local history remains available without a live connection.",
            "Войдите в Codex Desktop и обновите данные в AI Usage. Приложение найдётся автоматически. Без подключения доступна локальная история.");
        retryButton.Content = T(russian, "Refresh", "Обновить");
        retryButton.IsEnabled = !demo && host?.IsRefreshing != true;
        sourceText.Text = State.Status switch
        {
            Status.Live => State.FromDesktop ? "Codex Desktop" : "Codex CLI",
            Status.Demo => T(russian, "Sample data", "Примеры данных"),
            Status.Local => T(russian, "Local sessions", "Локальные сеансы"),
            Status.Cached => T(russian, "Last known limits", "Последние данные"),
            Status.Loading => T(russian, "Checking…", "Проверка…"),
            _ => T(russian, "Connection unavailable", "Нет подключения")
        };
    }

    public override void FocusAccountView() => retryButton?.Focus();
}
