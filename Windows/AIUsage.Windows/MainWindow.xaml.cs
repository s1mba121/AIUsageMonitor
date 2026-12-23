using System.ComponentModel;
using System.Diagnostics;
using System.Net.Http;
using System.Windows.Threading;
using System.Windows.Shell;
using Forms = System.Windows.Forms;

namespace AIUsage.Desktop;

public partial class MainWindow : Wpf.Ui.Controls.FluentWindow, IDisposable
{
    private readonly bool demo;
    private readonly Forms.NotifyIcon tray;
    private readonly Forms.ContextMenuStrip menu = new();
    private readonly System.Drawing.Icon icon;
    private readonly TaskbarWidget dock;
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
    private bool fromEnvironment, stored, storageFailed, rememberOnSuccess;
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
        if (!demo)
        {
            token = Environment.GetEnvironmentVariable("CURSOR_USAGE_TOKEN");
            fromEnvironment = !string.IsNullOrWhiteSpace(token);
            if (!fromEnvironment)
            {
                token = WindowsIntegration.ReadToken(out storageFailed);
                stored = token != null;
            }
        }
        InitializeComponent();
        Width = Math.Clamp(SystemParameters.WorkArea.Width - 16, MinWidth, Width);
        Height = Math.Clamp(SystemParameters.WorkArea.Height - 16, MinHeight, Height);
        CursorCard.SetupRequested += () =>
        {
            SelectPage(AccountsTab);
            Dispatcher.InvokeAsync(() =>
            {
                ConnectCard.BringIntoView();
                if (Token.IsVisible) Token.Focus();
                else Connect.Focus();
            }, DispatcherPriority.Loaded);
        };
        CodexCard.SetupRequested += () => SelectPage(AccountsTab);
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
        menu.Items.Add("", null, (_, _) => { Reveal(); SelectPage(SettingsTab); });
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("", null, (_, _) => Application.Current.Shutdown());
        tray = new Forms.NotifyIcon { Icon = icon, Text = "AI Usage", ContextMenuStrip = menu, Visible = !smoke };
        tray.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) Reveal(); };
        tray.BalloonTipClicked += (_, _) => Reveal();
        refreshTimer.Tick += async (_, _) => await RefreshAsync();
        layoutTimer.Tick += (_, _) => { PositionMeter(); if (DateTimeOffset.Now >= nextExpiry) Render(); };
        Closing += OnClosing;
        Localize();
    }

    internal async void StartMonitoring()
    {
        StartUpdates();
        layoutTimer.Start();
        refreshTimer.Start();
        Render();
        PositionMeter();
        await RefreshAsync();
    }

    internal void Reveal()
    {
        if (disposed) return;
        SelectPage(HomeTab);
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

    private void Navigate(object sender, RoutedEventArgs e) => SelectPage((RadioButton)sender);

    private void SelectPage(RadioButton page)
    {
        page.IsChecked = true;
        Overview.Visibility = page == HomeTab ? Visibility.Visible : Visibility.Collapsed;
        Accounts.Visibility = page == AccountsTab ? Visibility.Visible : Visibility.Collapsed;
        Preferences.Visibility = page == SettingsTab ? Visibility.Visible : Visibility.Collapsed;
        InfoPage.Visibility = page == AboutTab ? Visibility.Visible : Visibility.Collapsed;
        Heading.Text = (string)page.Content;
        if (page != AccountsTab) Token.Clear();
        PageScroll.ScrollToTop();
    }

    private void ToggleMenu(object sender, RoutedEventArgs e)
    {
        Rail.Width = Rail.Width > 56 ? 56 : 166;
    }

    private void LayoutChanged(object sender, SizeChangedEventArgs e)
    {
        if (!e.WidthChanged) return;
        if (ActualWidth < 610 && Rail.Width > 56) Rail.Width = 56;
        ExpandMenu.IsEnabled = ActualWidth >= 610;
        int columns = e.NewSize.Width >= 724 ? 2 : 1;
        Providers.Columns = Shortcuts.Columns = Preferences.Columns = Accounts.Columns = columns;
    }

    private void OpenAccounts(object sender, RoutedEventArgs e) => SelectPage(AccountsTab);

    private void OpenTaskbar(object sender, RoutedEventArgs e)
    {
        SelectPage(SettingsTab);
        Dispatcher.InvokeAsync(() => Pin.BringIntoView(), DispatcherPriority.Loaded);
    }

    private void Localize()
    {
        ready = false;
        Title = demo ? T("AI Usage · Demo", "AI Usage · Демо") : "AI Usage";
        Refresh.ToolTip = T("Refresh", "Обновить");
        System.Windows.Automation.AutomationProperties.SetName(Refresh, (string)Refresh.ToolTip);
        HomeTab.Content = T("Overview", "Главная");
        AccountsTab.Content = T("Accounts", "Аккаунты");
        SettingsTab.Content = T("Settings", "Настройки");
        AboutTab.Content = T("About", "О приложении");
        ExpandMenu.ToolTip = T("Toggle navigation", "Развернуть или свернуть меню");
        System.Windows.Automation.AutomationProperties.SetName(ExpandMenu, (string)ExpandMenu.ToolTip);
        PeriodLabel.Text = T("Limits and usage", "Лимиты и расход");
        ControlsTitle.Text = T("Control panel", "Панель управления");
        RetryCodex.Content = T("Refresh", "Обновить");
        Period.ItemsSource = new[] { T("Last 7 days", "За 7 дней"), T("Last 30 days", "За 30 дней") };
        Period.SelectedIndex = options.Days == 7 ? 0 : 1;
        LocalizeUpdate();
        GeneralTitle.Text = T("General", "Основные");
        TaskbarTitle.Text = T("Taskbar", "Панель задач");
        Startup.Content = T("Start minimized at sign-in", "Запускать в трее при входе в Windows");
        Startup.Visibility = demo ? Visibility.Collapsed : Visibility.Visible;
        if (demo)
        {
            Startup.IsChecked = false;
            Startup.IsEnabled = false;
        }
        else if (!PackagedApp.IsPackaged)
        {
            Startup.IsEnabled = WindowsIntegration.CanStart;
            Startup.IsChecked = Startup.IsEnabled && WindowsIntegration.StartsAtLogin();
        }
        else
        {
            Startup.IsEnabled = false;
            Startup.ToolTip = null;
            _ = RefreshStartupAsync();
        }
        StoreUpdates.Visibility = PackagedApp.IsPackaged ? Visibility.Visible : Visibility.Collapsed;
        StoreUpdates.Text = T("Microsoft Store installs updates automatically.",
            "Microsoft Store устанавливает обновления автоматически.");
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
        Remaining.Content = T("Show remaining quota", "Показывать остаток лимита");
        Remaining.IsChecked = options.Remaining;
        Manual.Content = T("Choose position manually", "Выбрать положение вручную");
        Manual.IsChecked = options.Position.HasValue;
        BarPosition.Visibility = options.Position.HasValue ? Visibility.Visible : Visibility.Collapsed;
        BarPosition.Value = options.Position ?? 0;
        System.Windows.Automation.AutomationProperties.SetName(BarPosition, T("Taskbar position", "Положение на панели задач"));
        Alerts.Content = T("Notify at 80%, 90% and 100%", "Уведомлять при 80%, 90% и 100%");
        Alerts.IsChecked = options.Alerts;
        Connect.IsEnabled = Remember.IsEnabled = RetryCodex.IsEnabled = !demo;
        CodexHelp.Text = T("Sign in to Codex Desktop, then refresh AI Usage. The desktop app is detected automatically. Local history remains available without a live connection.",
            "Войдите в Codex Desktop и обновите данные в AI Usage. Приложение найдётся автоматически. Без подключения доступна локальная история.");
        Remember.Content = T("Remember on this PC", "Запомнить на этом компьютере");
        System.Windows.Automation.AutomationProperties.SetName(Token, T("Cursor access token", "Токен доступа Cursor"));
        UpdateConnection();
        VersionText.Text = "v" + typeof(App).Assembly.GetName().Version?.ToString(3);
        LicenseTitle.Text = T("Open source licenses", "Лицензии открытого ПО");
        if (LicenseRows.Children.Count == 0) AddLicenses();
        About.Text = $"Windows  ·  {VersionText.Text}";
        var about = T("Track Cursor and Codex usage from your Windows taskbar. AI Usage is independent of Cursor and OpenAI.",
            "Следите за расходом Cursor и Codex на панели задач Windows. AI Usage — независимое приложение, не связанное с Cursor или OpenAI.");
        if (PackagedApp.IsPackaged)
            about += "\n\n" + T("Microsoft Store build. Updates are delivered by Microsoft Store.",
                "Сборка Microsoft Store. Обновления устанавливаются через Microsoft Store.");
        AboutText.Text = about;
        Privacy.Content = T("Privacy Policy  ↗", "Политика конфиденциальности  ↗");
        foreach (var (box, label) in new[] { (LanguageChoice, LanguageLabel), (Interval, IntervalLabel), (Period, PeriodLabel) })
            System.Windows.Automation.AutomationProperties.SetName(box, label.Text);
        Quit.Content = T("Quit", "Выйти");
        menu.Items[0].Text = Title;
        menu.Items[1].Text = T("Settings", "Настройки");
        menu.Items[3].Text = T("Quit", "Выйти");
        Heading.Text = (string)new[] { HomeTab, AccountsTab, SettingsTab, AboutTab }
            .First(tab => tab.IsChecked == true).Content;
        ready = true;
    }

    private void UpdateConnection()
    {
        bool connected = !string.IsNullOrWhiteSpace(token);
        if (demo)
        {
            Token.Visibility = Remember.Visibility = Connect.Visibility = Visibility.Collapsed;
            ConnectHelp.Text = T("Account connections are disabled in demo mode.", "В деморежиме подключение аккаунтов отключено.");
            return;
        }
        ConnectHelp.Text = fromEnvironment
            ? T("Using CURSOR_USAGE_TOKEN. Disconnecting lasts until restart.",
                "Задан CURSOR_USAGE_TOKEN. Отключение действует до перезапуска.")
            : stored ? T("Saved for your Windows account. Disconnect to remove the token.",
                "Токен сохранён для вашей учётной записи Windows. Отключите Cursor, чтобы удалить его.")
            : connected ? T("Token in use for this session.", "Токен действует в этом сеансе.")
            : T("Enter a Cursor access token, not your password. AI Usage sends it only to api2.cursor.sh.",
                "Введите токен доступа Cursor. Пароль не подходит. Токен отправляется только на api2.cursor.sh.");
        Token.Visibility = Remember.Visibility = connected ? Visibility.Collapsed : Visibility.Visible;
        Connect.Content = connected ? T("Disconnect", "Отключить") : T("Connect", "Подключить");
    }

    private async void ChangeStartup(object sender, RoutedEventArgs e)
    {
        if (demo || !ready) return;
        bool enable = Startup.IsChecked == true;
        Startup.IsEnabled = false;
        var result = await WindowsIntegration.SetStartupAsync(enable);
        if (disposed) return;
        if (!PackagedApp.IsPackaged)
        {
            Startup.IsEnabled = WindowsIntegration.CanStart;
            Startup.IsChecked = Startup.IsEnabled && WindowsIntegration.StartsAtLogin();
            if (result != StartupChangeResult.Success)
                MessageBox.Show(this, T("Could not change startup settings.", "Не удалось изменить автозапуск."), Title);
            return;
        }
        await RefreshStartupAsync();
        if (disposed) return;
        switch (result)
        {
            case StartupChangeResult.DisabledByUser:
                MessageBox.Show(this, T("Startup is disabled for AI Usage in Windows Settings. Open Settings → Apps → Startup and turn on AI Usage.",
                    "Автозапуск AI Usage отключён в параметрах Windows. Откройте «Параметры → Приложения → Автозагрузка» и включите AI Usage."), Title);
                break;
            case StartupChangeResult.DisabledByPolicy:
                MessageBox.Show(this, T("Startup is disabled by your organization's policy.",
                    "Автозапуск отключён политикой организации."), Title);
                break;
            case StartupChangeResult.Success:
                break;
            default:
                MessageBox.Show(this, T("Could not change startup settings.", "Не удалось изменить автозапуск."), Title);
                break;
        }
    }

    private async Task RefreshStartupAsync()
    {
        if (demo || disposed || !PackagedApp.IsPackaged) return;
        var state = await WindowsIntegration.GetStartupStateAsync();
        if (disposed || demo || !PackagedApp.IsPackaged) return;
        Startup.IsChecked = state == StartupState.Enabled;
        Startup.IsEnabled = state is StartupState.Enabled or StartupState.Disabled;
        Startup.ToolTip = state switch
        {
            StartupState.DisabledByUser => T("Disabled in Windows Settings. Turn on AI Usage in Settings → Apps → Startup.",
                "Отключено в параметрах Windows. Включите AI Usage в «Параметры → Приложения → Автозагрузка»."),
            StartupState.DisabledByPolicy => T("Disabled by organization policy", "Отключено политикой организации"),
            StartupState.Unavailable => T("Startup settings are unavailable", "Настройки автозапуска недоступны"),
            _ => null
        };
        System.Windows.Automation.AutomationProperties.SetHelpText(Startup, Startup.ToolTip as string ?? "");
    }

    private void KeyPressed(object sender, System.Windows.Input.KeyEventArgs e)
    {
        if (e.Key == System.Windows.Input.Key.Escape)
        {
            if (!Overview.IsVisible) SelectPage(HomeTab);
            else Close();
            e.Handled = true;
        }
        else if (e.Key == System.Windows.Input.Key.F5)
        {
            if (!updating) RefreshClick(this, e);
            e.Handled = true;
        }
    }

    internal void ShowAbout() => SelectPage(AboutTab);

    internal void VerifyViews()
    {
        SelectPage(AccountsTab);
        UpdateLayout();
        if (!Accounts.IsVisible || !ConnectCard.IsVisible) throw new InvalidOperationException("Accounts");
        ShowAbout();
        UpdateLayout();
        if (LicenseRows.Children.Count < 5 || !File.Exists(Path.Combine(AppContext.BaseDirectory, "AI-Usage-LICENSE.txt")))
            throw new InvalidOperationException("Missing license information");
        if (!AboutIcon.IsVisible || Math.Abs(AboutIcon.ActualWidth - 64) > 1 || Math.Abs(AboutIcon.ActualHeight - 64) > 1)
            throw new InvalidOperationException("About icon layout failed");
        AppMark.VerifyEdges();
        SelectPage(SettingsTab);
        UpdateLayout();
        if (!Preferences.IsVisible || ProviderChoice.Items.Count != 3) throw new InvalidOperationException("Settings");
        LanguageChoice.SelectedIndex = 1 - LanguageChoice.SelectedIndex;
        SelectPage(HomeTab);
        UpdateLayout();
        if (Providers.Columns == 2 && CursorCard.TranslatePoint(new Point(), this).X >= CodexCard.TranslatePoint(new Point(), this).X)
            throw new InvalidOperationException("Horizontal layout");
        if (!Overview.IsVisible || !CursorCard.IsVisible || !CodexCard.IsVisible ||
            cursor.Status != Status.Demo || codex.Totals?.Daily.Length != options.Days)
            throw new InvalidOperationException("Usage view");
        PageContent.MaxWidth = 390;
        UpdateLayout();
        if (Providers.Columns != 1 || CursorCard.TranslatePoint(new Point(), this).Y >= CodexCard.TranslatePoint(new Point(), this).Y)
            throw new InvalidOperationException("Compact layout");
        PageContent.ClearValue(MaxWidthProperty);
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
            Remaining = Remaining.IsChecked == true,
            Position = Manual.IsChecked == true ? (int)BarPosition.Value : null,
            Alerts = Alerts.IsChecked == true
        };
        Save();
        Localize();
        Render();
        PositionMeter();
    }

    private async void PeriodChanged(object sender, RoutedEventArgs e)
    {
        if (!ready) return;
        options = options with { Days = Period.SelectedIndex == 0 ? 7 : 30 };
        cursor = cursor with { Totals = null };
        codex = codex with { Totals = null };
        Render();
        Save();
        await RefreshAsync();
    }

    private async void ConnectClick(object sender, RoutedEventArgs e)
    {
        if (demo) return;
        if (string.IsNullOrWhiteSpace(token) && string.IsNullOrWhiteSpace(Token.Password))
        {
            Token.Focus();
            return;
        }
        if (stored && !WindowsIntegration.StoreToken(null))
        {
            MessageBox.Show(this, T("Could not delete the saved token.", "Не удалось удалить токен."), Title);
            return;
        }
        rememberOnSuccess = string.IsNullOrWhiteSpace(token) && Remember.IsChecked == true;
        Remember.IsChecked = false;
        stored = storageFailed = fromEnvironment = false;
        token = string.IsNullOrWhiteSpace(token) ? Token.Password.Trim() : null;
        Token.Clear();
        cursor = Usage.Missing(token == null ? Status.Disconnected : Status.Loading);
        thresholds[0] = new();
        SelectPage(HomeTab);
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
        attached = options.Pin ? dock.Position(options.Position, options.Russian) : dock.Hide();
        MeterDetail.Text = !attached ? dock.Detail : options.Position.HasValue
            ? T("Manual position", "Положение выбрано вручную")
            : T("Leftmost free space", "У левого края панели задач");
        MeterDetail.ToolTip = dock.Detail;
        DockStatus.Text = options.Providers switch
        {
            _ when !options.Pin => T("Available in the system tray.", "Доступно в трее."),
            _ when !attached => dock.Detail,
            TaskbarProviders.Cursor => "Cursor",
            TaskbarProviders.Codex => T("Codex · 5 hours and week", "Codex · 5 часов и неделя"),
            _ => T("Cursor and Codex", "Cursor и Codex")
        };
    }

    private async Task<Usage> ReadCodex(int days, CancellationToken ct)
    {
        var local = Task.Run(() => sessions.Read(DateTimeOffset.UtcNow, days, ct), ct);
        Limits? live = null;
        bool failed = false;
        bool fromDesktop = false;
        try
        {
            var localData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            var executables = CodexDesktop.Executables(localData, CodexPackage.InstalledPath());
            (live, fromDesktop) = await CodexClient.LiveAsync(ct, executables);
        }
        catch (Exception ex) when (ex is IOException or InvalidOperationException or Win32Exception
            or System.Text.Json.JsonException or OperationCanceledException or UnauthorizedAccessException) { failed = true; }
        Usage data;
        try { data = await local; }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { data = Usage.Missing(Status.Failed); }
        if (live is { Empty: false }) return new(live, data.Totals, Status.Live, DateTimeOffset.UtcNow) { FromDesktop = fromDesktop };
        return failed && data.Status == Status.Disconnected ? Usage.Missing(Status.Failed) : data;
    }

    private async Task RefreshAsync()
    {
        if (disposed) return;
        if (updating) { pending = true; return; }
        updating = true;
        Refresh.IsEnabled = RetryCodex.IsEnabled = false;
        Footer.Text = T("Refreshing…", "Обновление…");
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
                var activity = Enumerable.Range(0, days).Select(i => new ActivityDay(
                    DateOnly.FromDateTime(now.LocalDateTime.AddDays(i + 1 - days)), (i * 19753 + 8400) % 72000)).ToArray();
                codex = new(new(new(64, now.AddHours(2)), new(32, now.AddDays(4)), "Plus"),
                    new([new("GPT-5", activity.Sum(x => x.Tokens))]) { Daily = activity }, Status.Demo);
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
                    if (rememberOnSuccess && data.Status == Status.Live)
                    {
                        stored = WindowsIntegration.StoreToken(key);
                        storageFailed = !stored;
                        rememberOnSuccess = false;
                        UpdateConnection();
                    }
                    if (data.Status == Status.Unauthorized) rememberOnSuccess = false;
                    cursor = cursor.OnRefresh(data, DateTimeOffset.Now);
                    Render();
                }
                var cursorUpdate = UpdateCursor();
                var result = await codexTask;
                if (!disposed && days == options.Days) { codex = codex.OnRefresh(result, DateTimeOffset.Now); Render(); }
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
                RetryCodex.IsEnabled = !demo;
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
        CodexSource.Text = codex.Status switch
        {
            Status.Live => codex.FromDesktop ? "Codex Desktop" : "Codex CLI",
            Status.Demo => T("Sample data", "Примеры данных"),
            Status.Local => T("Local sessions", "Локальные сеансы"),
            Status.Cached => T("Last known limits", "Последние данные"),
            Status.Loading => T("Checking…", "Проверка…"),
            _ => T("Connection unavailable", "Нет подключения")
        };
        AccountSummary.Text = demo ? T("Sample data", "Примеры данных") : (cursor.Status == Status.Live, codex.Status == Status.Live) switch
        {
            (true, true) => "Cursor · " + CodexSource.Text,
            (true, false) => "Cursor",
            (false, true) => CodexSource.Text,
            _ => T("Manage connections", "Управление подключениями")
        };
        var a = cursor.Visible(now);
        var b = codex.Visible(now);
        nextExpiry = new[] { a.Primary?.Reset, b.Primary?.Reset, b.Weekly?.Reset,
            cursor.Observed?.AddHours(1), codex.Observed?.AddHours(1) }
            .Where(x => x > now).Min() ?? DateTimeOffset.MaxValue;
        string shortLabel = T("5h", "5 ч"), week = T("week", "нед.");
        var readout = TaskbarReadout.Create(options.Providers, a, b, options.Russian, options.Remaining);
        tray.Text = (demo ? "Demo · " : "") + readout.Tooltip;
        var peak = readout.Peak;
        TaskbarItemInfo ??= new TaskbarItemInfo();
        TaskbarItemInfo.Description = readout.Tooltip;
        TaskbarItemInfo.ProgressState = !options.Pin || peak == null ? TaskbarItemProgressState.None
            : peak >= 100 ? TaskbarItemProgressState.Error
            : peak >= 80 ? TaskbarItemProgressState.Paused : TaskbarItemProgressState.Normal;
        TaskbarItemInfo.ProgressValue = Math.Min(1, (peak ?? 0) / 100);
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
            : storageFailed ? T("Could not access saved Cursor token", "Не удалось прочитать или сохранить токен Cursor")
            : demo ? T("Demo · Sample data", "Демо · Примеры данных")
            : checkedAt == null ? T("Checking…", "Проверка…")
            : T("Checked at ", "Проверено в ") + checkedAt.Value.ToString("HH:mm");
    }

    private async void InstallClick(object sender, RoutedEventArgs e) => await InstallAsync();
    private async void RefreshClick(object sender, RoutedEventArgs e) => await RefreshAsync();
    private void QuitClick(object sender, RoutedEventArgs e) => Application.Current.Shutdown();
    private void AddLicenses()
    {
        void Add(string name, string file, bool optional = false)
        {
            var path = Path.Combine(AppContext.BaseDirectory, file);
            if (!File.Exists(path) && optional) return;
            var row = new Expander { Header = name, Margin = new Thickness(0, 0, 0, 6) };
            row.Expanded += (_, _) =>
            {
                if (row.Content != null) return;
                try
                {
                    row.Content = new TextBox
                    {
                        Text = File.ReadAllText(path), IsReadOnly = true, TextWrapping = TextWrapping.Wrap,
                        MaxHeight = 220, VerticalScrollBarVisibility = ScrollBarVisibility.Auto
                    };
                }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
                {
                    row.Content = new TextBlock { Text = T("Unable to read ", "Не удалось прочитать ") + file };
                }
            };
            LicenseRows.Children.Add(row);
        }
        Add("AI Usage  ·  © 2026 s1mba121", "NOTICE.txt");
        Add("GNU GPL  ·  GPL-3.0-or-later", "AI-Usage-LICENSE.txt");
        Add("WPF UI + Abstractions  4.3.0  ·  MIT", "WPF-UI-LICENSE.txt");
        Add("Lobe Icons  ·  MIT", "LobeIcons-LICENSE.txt");
        Add("System.Security.Cryptography.ProtectedData  10.0.0  ·  MIT", "DotNet-LICENSE.txt");
        Add(".NET 10  ·  LICENSE", "LICENSE.txt", optional: true);
        Add(".NET 10  ·  Third-party notices", "ThirdPartyNotices.txt", optional: true);
    }

    private void GitHubClick(object sender, RoutedEventArgs e)
    {
        OpenUrl("https://github.com/s1mba121/AIUsageMonitor", "GitHub");
    }

    private void PrivacyClick(object sender, RoutedEventArgs e)
    {
        OpenUrl("https://github.com/s1mba121/AIUsageMonitor/blob/main/docs/privacy.md",
            T("Privacy Policy", "Политика конфиденциальности"));
    }

    private void OpenUrl(string url, string title)
    {
        try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); }
        catch (Win32Exception) { MessageBox.Show(this, url, title); }
    }

    public void Dispose()
    {
        disposed = true;
        refreshTimer.Stop();
        layoutTimer.Stop();
        updateTimer?.Stop();
        lifetime.Cancel();
        updates?.Dispose();
        dock.Dispose();
        tray.Visible = false;
        tray.Dispose();
        menu.Dispose();
        icon.Dispose();
        http.Dispose();
        lifetime.Dispose();
    }
}
