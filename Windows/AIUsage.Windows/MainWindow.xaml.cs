using System.ComponentModel;
using System.Diagnostics;
using System.Net.Http;
using System.Windows.Threading;
using System.Windows.Shell;
using Forms = System.Windows.Forms;

namespace AIUsage.Desktop;

public partial class MainWindow : Window, IDisposable
{
    private readonly bool demo;
    private readonly Forms.NotifyIcon tray;
    private readonly Forms.ContextMenuStrip menu = new();
    private readonly System.Drawing.Icon icon;
    private readonly TaskbarWidget dock;
    private readonly Meter desktop = new();
    private Window? floatingWindow;
    private readonly DispatcherTimer refreshTimer = new();
    private readonly DispatcherTimer layoutTimer = new() { Interval = TimeSpan.FromMilliseconds(600) };
    private readonly HttpClient http = new(new HttpClientHandler { AllowAutoRedirect = false })
        { Timeout = TimeSpan.FromSeconds(10) };
    private readonly Sessions sessions = new(Environment.GetEnvironmentVariable("CODEX_HOME") ??
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".codex"));
    private readonly Threshold[] thresholds = [new(), new(), new()];
    private readonly CancellationTokenSource lifetime = new();
    private Options options;
    private string? token;
    private Usage cursor = Usage.Missing(Status.Loading), codex = Usage.Missing(Status.Loading);
    private bool ready, updating, pending, disposed, attached, saveFailed;
    private DateTimeOffset? checkedAt;
    private DateTimeOffset nextExpiry = DateTimeOffset.MinValue;
    private string T(string en, string ru) => options.Russian ? ru : en;

    public MainWindow(bool demo, bool smoke)
    {
        this.demo = demo;
        options = Options.Load(demo);
        if (smoke) options = options with { Pin = false };
        if (!demo) token = Environment.GetEnvironmentVariable("CURSOR_USAGE_TOKEN");
        InitializeComponent();
        dock = new(provider =>
        {
            Reveal();
            var card = provider == TaskbarProviders.Codex ? CodexCard : CursorCard;
            Dispatcher.InvokeAsync(() => card.BringIntoView(), DispatcherPriority.Loaded);
        });
        using var resource = Application.GetResourceStream(new Uri("AIUsage.ico", UriKind.Relative))!.Stream;
        using var loaded = new System.Drawing.Icon(resource, 32, 32);
        icon = (System.Drawing.Icon)loaded.Clone();
        menu.Items.Add("AI Usage", null, (_, _) => Reveal());
        menu.Items.Add("", null, (_, _) => { Reveal(); ShowSettings(true); });
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("", null, (_, _) => Application.Current.Shutdown());
        tray = new Forms.NotifyIcon { Icon = icon, Text = "AI Usage", ContextMenuStrip = menu, Visible = true };
        tray.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) Reveal(); };
        tray.BalloonTipClicked += (_, _) => Reveal();
        refreshTimer.Tick += async (_, _) => await RefreshAsync();
        layoutTimer.Tick += (_, _) => { PositionMeter(); if (DateTimeOffset.Now >= nextExpiry) Render(); };
        Closing += OnClosing;
        Loaded += Start;
        Localize();
    }

    private async void Start(object sender, RoutedEventArgs e)
    {
        Loaded -= Start;
        layoutTimer.Start();
        refreshTimer.Start();
        ShowFloating();
        Render();
        var refresh = RefreshAsync();
        PositionMeter();
        await refresh;
    }

    private void Reveal()
    {
        if (disposed) return;
        ShowSettings(false);
        Show();
        if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
        Activate();
    }

    private void OnClosing(object? sender, CancelEventArgs e)
    {
        if (disposed || Dispatcher.HasShutdownStarted) return;
        e.Cancel = true;
        Token.Clear();
        Hide();
    }

    private void ShowSettings(bool visible)
    {
        Preferences.Visibility = visible ? Visibility.Visible : Visibility.Collapsed;
        Overview.Visibility = visible ? Visibility.Collapsed : Visibility.Visible;
        if (!visible) Token.Clear();
        Heading.Text = visible ? T("Settings", "Настройки") : T("Usage", "Расход");
        SettingsGlyph.Text = visible ? "\uE72B" : "\uE713";
        Settings.ToolTip = visible ? T("Back", "Назад") : T("Settings", "Настройки");
        System.Windows.Automation.AutomationProperties.SetName(Settings, (string)Settings.ToolTip);
    }

    private void Localize()
    {
        ready = false;
        Title = demo ? T("AI Usage · Demo", "AI Usage · Демо") : "AI Usage";
        Refresh.ToolTip = T("Refresh", "Обновить");
        System.Windows.Automation.AutomationProperties.SetName(Refresh, (string)Refresh.ToolTip);
        PeriodLabel.Text = T("Token history", "История токенов");
        Period.ItemsSource = new[] { T("Last 7 days", "За 7 дней"), T("Last 30 days", "За 30 дней") };
        Period.SelectedIndex = options.Days == 7 ? 0 : 1;
        LanguageLabel.Text = T("Language", "Язык");
        LanguageChoice.SelectedIndex = options.Russian ? 1 : 0;
        IntervalLabel.Text = T("Refresh every", "Обновлять каждые");
        Interval.ItemsSource = new[] { T("30 seconds", "30 секунд"), T("1 minute", "1 минуту"), T("5 minutes", "5 минут") };
        Interval.SelectedIndex = options.Seconds switch { 30 => 0, 60 => 1, _ => 2 };
        refreshTimer.Interval = TimeSpan.FromSeconds(options.Seconds);
        Pin.Content = T("Show on the taskbar", "Показывать на панели задач");
        Pin.IsChecked = options.Pin;
        Placement.Visibility = options.Pin ? Visibility.Visible : Visibility.Collapsed;
        ProviderLabel.Text = T("Services", "Сервисы");
        BothLabel.Text = T("Both", "Оба");
        ProviderChoice.SelectedIndex = (int)options.Providers;
        System.Windows.Automation.AutomationProperties.SetName(ProviderChoice, ProviderLabel.Text);
        Embedded.Content = T("Embed directly in Explorer", "Встроить в Проводник");
        Embedded.IsChecked = !options.UseOverlay;
        Manual.Content = T("Choose position manually", "Выбрать положение вручную");
        Manual.IsChecked = options.Position.HasValue;
        BarPosition.Visibility = options.Position.HasValue ? Visibility.Visible : Visibility.Collapsed;
        BarPosition.Value = options.Position ?? 0;
        System.Windows.Automation.AutomationProperties.SetName(BarPosition, T("Taskbar position", "Положение на панели задач"));
        Floating.Content = T("Floating widget", "Плавающий виджет");
        Floating.IsChecked = options.Floating;
        Alerts.Content = T("Notify at 80% and 100%", "Уведомлять при 80% и 100%");
        Alerts.IsChecked = options.Alerts;
        ConnectCard.Visibility = demo ? Visibility.Collapsed : Visibility.Visible;
        ConnectHelp.Text = T("Cursor access token for this session only. Sent only to api2.cursor.sh.",
            "Токен доступа Cursor на время сеанса. Отправляется только на api2.cursor.sh.");
        System.Windows.Automation.AutomationProperties.SetName(Token, T("Cursor access token", "Токен доступа Cursor"));
        Connect.Content = string.IsNullOrWhiteSpace(token) ? T("Connect", "Подключить") : T("Disconnect", "Отключить");
        Token.IsEnabled = string.IsNullOrWhiteSpace(token);
        About.Text = $"AI Usage  {typeof(App).Assembly.GetName().Version?.ToString(3)}  ·  Windows Preview 5";
        Quit.Content = T("Quit", "Выйти");
        menu.Items[0].Text = Title;
        menu.Items[1].Text = T("Settings", "Настройки");
        menu.Items[3].Text = T("Quit", "Выйти");
        ShowSettings(Preferences.Visibility == Visibility.Visible);
        ready = true;
    }

    private void Save()
    {
        saveFailed = !demo && !options.Save();
    }

    private void OptionsChanged(object sender, RoutedEventArgs e)
    {
        if (!ready) return;
        options = options with
        {
            Russian = LanguageChoice.SelectedIndex == 1,
            Seconds = Interval.SelectedIndex switch { 0 => 30, 1 => 60, _ => 300 },
            Pin = Pin.IsChecked == true,
            Providers = ProviderChoice.SelectedIndex < 0 ? options.Providers : (TaskbarProviders)ProviderChoice.SelectedIndex,
            UseOverlay = Embedded.IsChecked != true,
            Position = Manual.IsChecked == true ? (int)BarPosition.Value : null,
            Floating = Floating.IsChecked == true,
            Alerts = Alerts.IsChecked == true
        };
        Save();
        Localize();
        ShowFloating();
        Render();
        PositionMeter();
    }

    private async void PeriodChanged(object sender, RoutedEventArgs e)
    {
        if (!ready) return;
        options = options with { Days = Period.SelectedIndex == 0 ? 7 : 30 };
        Save();
        await RefreshAsync();
    }

    private async void ConnectClick(object sender, RoutedEventArgs e)
    {
        if (string.IsNullOrWhiteSpace(token) && string.IsNullOrWhiteSpace(Token.Password)) return;
        token = string.IsNullOrWhiteSpace(token) ? Token.Password.Trim() : null;
        Token.Clear();
        cursor = Usage.Missing(token == null ? Status.Disconnected : Status.Loading);
        thresholds[0] = new();
        ShowSettings(false);
        Localize();
        Render();
        await RefreshAsync();
    }

    private void MoveMeter(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (!ready || !options.Position.HasValue) return;
        options = options with { Position = (int)Math.Round(e.NewValue) };
        Save();
        PositionMeter();
    }

    private void PositionMeter()
    {
        if (disposed) return;
        attached = options.Pin ? dock.Position(options.Position, !options.UseOverlay, options.Russian) : dock.Hide();
        MeterDetail.Text = !attached ? dock.Detail : options.Position.HasValue
            ? T("Manual position", "Положение выбрано вручную")
            : T("Leftmost free space", "У левого края панели задач");
        MeterDetail.ToolTip = dock.Detail;
        DockStatus.Text = options.Providers switch
        {
            _ when !options.Pin => T("Available in the system tray.", "Доступно в трее."),
            _ when !attached => dock.Detail,
            TaskbarProviders.Cursor => T("Taskbar · Cursor usage", "На панели задач · расход Cursor"),
            TaskbarProviders.Codex => T("Taskbar · Codex (5h · week)", "На панели задач · Codex (5 ч · неделя)"),
            _ => T("Taskbar · Cursor and Codex (5h · week)", "На панели задач · Cursor и Codex (5 ч · неделя)")
        };
    }

    private void ShowFloating()
    {
        if (!options.Floating) { floatingWindow?.Hide(); return; }
        if (floatingWindow == null)
        {
            floatingWindow = new Window
            {
                Content = desktop, WindowStyle = WindowStyle.None, ShowInTaskbar = false, Topmost = true,
                ResizeMode = ResizeMode.NoResize, AllowsTransparency = true, Background = Brushes.Transparent,
                SizeToContent = SizeToContent.WidthAndHeight, ShowActivated = false,
                Left = SystemParameters.WorkArea.Right - desktop.Width - 16,
                Top = SystemParameters.WorkArea.Bottom - desktop.Height - 16
            };
            floatingWindow.MouseLeftButtonDown += (_, e) =>
            {
                if (e.ClickCount == 2) Reveal();
                else floatingWindow.DragMove();
            };
            floatingWindow.Closing += (_, e) =>
            {
                if (disposed || Dispatcher.HasShutdownStarted) return;
                e.Cancel = true;
                floatingWindow.Hide();
                options = options with { Floating = false };
                Floating.IsChecked = false;
                Save();
            };
        }
        floatingWindow.Show();
    }

    private async Task<Usage> ReadCodex(int days, CancellationToken ct)
    {
        var local = Task.Run(() => sessions.Read(DateTimeOffset.UtcNow, days, ct), ct);
        Limits? live = null;
        bool failed = false;
        try { live = await CodexClient.LiveAsync(ct); }
        catch (Exception ex) when (ex is IOException or InvalidOperationException or Win32Exception
            or System.Text.Json.JsonException or OperationCanceledException or UnauthorizedAccessException) { failed = true; }
        Usage data;
        try { data = await local; }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { data = Usage.Missing(Status.Failed); }
        if (live is { Empty: false }) return new(live, data.Totals, Status.Live, DateTimeOffset.UtcNow);
        return failed && data.Status == Status.Disconnected ? Usage.Missing(Status.Failed) : data;
    }

    private async Task RefreshAsync()
    {
        if (disposed) return;
        if (updating) { pending = true; return; }
        updating = true;
        Refresh.IsEnabled = false;
        int days = options.Days;
        var key = token;
        var ct = lifetime.Token;
        try
        {
            if (demo)
            {
                var now = DateTimeOffset.Now;
                cursor = new(new(new(42.6, now.AddDays(3)), Plan: "Pro"),
                    new([new("Grok", days * 18400), new("Auto", days * 4300)], days * 8, days * 0.81), Status.Demo);
                codex = new(new(new(64, now.AddHours(2)), new(32, now.AddDays(4)), "Plus"),
                    new([new("GPT-5", days * 36110)]), Status.Demo);
            }
            else
            {
                var codexTask = Task.Run(() => ReadCodex(days, ct), ct);
                var cursorTask = new CursorClient(http).ReadAsync(key, days, ct);
                async Task UpdateCursor()
                {
                    Usage data;
                    try { data = await cursorTask; }
                    catch (Exception ex) when (ex is HttpRequestException or FormatException or OperationCanceledException
                        or ArgumentException or System.Text.Json.JsonException) { data = Usage.Missing(Status.Failed); }
                    if (disposed || key != token || days != options.Days) return;
                    cursor = data;
                    Render();
                }
                var cursorUpdate = UpdateCursor();
                var result = await codexTask;
                if (!disposed && days == options.Days) { codex = result; Render(); }
                await cursorUpdate;
            }
            if (disposed) return;
            checkedAt = DateTimeOffset.Now;
            Render();
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested) { }
        finally
        {
            updating = false;
            if (!disposed)
            {
                Refresh.IsEnabled = true;
                if (pending) { pending = false; await RefreshAsync(); }
            }
        }
    }

    private void Render()
    {
        if (disposed) return;
        var now = DateTimeOffset.Now;
        CursorCard.Render("Cursor", cursor, now, options.Russian);
        CodexCard.Render("Codex", codex, now, options.Russian);
        var a = cursor.Visible(now);
        var b = codex.Visible(now);
        nextExpiry = new[] { a.Primary?.Reset, b.Primary?.Reset, b.Weekly?.Reset,
            cursor.Observed?.AddHours(1), codex.Observed?.AddHours(1) }
            .Where(x => x > now).Min() ?? DateTimeOffset.MaxValue;
        string shortLabel = T("5h", "5 ч"), week = T("week", "нед.");
        var summary = $"Cursor {a.Primary?.Percent ?? "—"}   Codex {shortLabel} {b.Primary?.Percent ?? "—"} / {week} {b.Weekly?.Percent ?? "—"}";
        var readout = TaskbarReadout.Create(options.Providers, a, b, options.Russian);
        tray.Text = (demo ? "Demo · " : "") + readout.Tooltip;
        var peak = readout.Peak;
        TaskbarItemInfo ??= new TaskbarItemInfo();
        TaskbarItemInfo.Description = readout.Tooltip;
        TaskbarItemInfo.ProgressState = !options.Pin || peak == null ? TaskbarItemProgressState.None
            : peak >= 100 ? TaskbarItemProgressState.Error
            : peak >= 80 ? TaskbarItemProgressState.Paused : TaskbarItemProgressState.Normal;
        TaskbarItemInfo.ProgressValue = Math.Min(1, (peak ?? 0) / 100);
        desktop.Render(a, b, summary);
        dock.Render(readout);
        void Alert(int index, string name, Limit? value)
        {
            if (thresholds[index].Crossed(value) && options.Alerts && !demo)
                tray.ShowBalloonTip(5000, "AI Usage", $"{name} · {value!.Percent} " + T("used", "использовано"), Forms.ToolTipIcon.Info);
        }
        Alert(0, "Cursor", a.Primary);
        Alert(1, "Codex " + shortLabel, b.Primary);
        Alert(2, "Codex " + week, b.Weekly);
        Footer.Text = saveFailed ? T("Could not save settings", "Не удалось сохранить настройки")
            : demo ? T("Demo · Sample data", "Демо · Примеры данных")
            : checkedAt == null ? T("Checking…", "Проверка…")
            : T("Checked at ", "Проверено в ") + checkedAt.Value.ToString("HH:mm");
    }

    private async void RefreshClick(object sender, RoutedEventArgs e) => await RefreshAsync();
    private void ToggleSettings(object sender, RoutedEventArgs e) => ShowSettings(Preferences.Visibility != Visibility.Visible);
    private void QuitClick(object sender, RoutedEventArgs e) => Application.Current.Shutdown();
    private void GitHubClick(object sender, RoutedEventArgs e)
    {
        const string url = "https://github.com/s1mba121/AIUsageMonitor";
        try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); }
        catch (Win32Exception) { MessageBox.Show(this, url, "GitHub"); }
    }

    public void Dispose()
    {
        disposed = true;
        refreshTimer.Stop();
        layoutTimer.Stop();
        lifetime.Cancel();
        dock.Dispose();
        tray.Visible = false;
        tray.Dispose();
        menu.Dispose();
        icon.Dispose();
        http.Dispose();
        lifetime.Dispose();
    }
}
