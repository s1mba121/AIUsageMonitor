using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Net.Http;
using System.Windows.Threading;
using System.Windows.Shell;
using Forms = System.Windows.Forms;

namespace AIUsage.Desktop;

public partial class MainWindow : Wpf.Ui.Controls.FluentWindow, IDisposable, IProviderUiHost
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
    private readonly CancellationTokenSource lifetime = new();
    private readonly ProviderRegistry registry;
    private readonly Dictionary<string, ProviderCard> providerCards = new();
    private readonly Dictionary<string, FrameworkElement> providerAccounts = new();
    private readonly Dictionary<string, CheckBox> providerToggles = new();
    private readonly Dictionary<string, Threshold> thresholds = new();
    private Options options;
    private bool ready, updating, pending, disposed, attached, saveFailed;
    private DateTimeOffset? checkedAt;
    private DateTimeOffset nextExpiry = DateTimeOffset.MinValue;
    private string T(string en, string ru) => options.Russian ? ru : en;
    public bool IsRefreshing => updating;

    public MainWindow(bool demo, bool smoke)
    {
        this.demo = demo;
        options = Options.Load(demo);
        if (smoke) options = options with { Pin = false };
        InitializeComponent();
        registry = AppProviders.Create(http, demo);
        if (!registry.Providers.Any(provider => options.ShowsProvider(provider.Id)))
            options = options with { HiddenProviderIds = [] };
        Width = Math.Clamp(SystemParameters.WorkArea.Width - 16, MinWidth, Width);
        Height = Math.Clamp(SystemParameters.WorkArea.Height - 16, MinHeight, Height);
        BuildProviderViews();
        dock = new TaskbarWidget(OpenProviderFromTaskbar, providerId => registry.Find(providerId)?.Icon);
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

    private void BuildProviderViews()
    {
        foreach (var provider in registry.Providers)
        {
            var card = new ProviderCard { Margin = new Thickness(6, 0, 6, 0), VerticalAlignment = VerticalAlignment.Top };
            card.SetupRequested += OpenProviderSetup;
            providerCards[provider.Id] = card;
            Providers.Children.Add(card);

            var toggle = new CheckBox
            {
                Tag = provider.Id,
                Margin = new Thickness(0, 3, 0, 3),
                VerticalContentAlignment = VerticalAlignment.Center,
                Content = ProviderToggleContent(provider)
            };
            toggle.Click += ProviderToggleClick;
            System.Windows.Automation.AutomationProperties.SetName(toggle, provider.Title);
            providerToggles[provider.Id] = toggle;
            ProviderToggles.Children.Add(toggle);

            if (provider.CreateAccountView(this) is FrameworkElement account)
            {
                providerAccounts[provider.Id] = account;
                Accounts.Children.Add(account);
            }
        }
    }

    private static StackPanel ProviderToggleContent(UsageProvider provider)
    {
        var content = new StackPanel { Orientation = Orientation.Horizontal };
        var icon = new System.Windows.Shapes.Path
        {
            Data = provider.Icon,
            Width = 16,
            Height = 16,
            Stretch = Stretch.Uniform,
            Margin = new Thickness(0, 0, 8, 0),
            VerticalAlignment = VerticalAlignment.Center
        };
        icon.SetResourceReference(System.Windows.Shapes.Shape.FillProperty, "TextFillColorPrimaryBrush");
        content.Children.Add(icon);
        content.Children.Add(new TextBlock { Text = provider.Title, VerticalAlignment = VerticalAlignment.Center });
        return content;
    }

    private void OpenProviderSetup(string providerId)
    {
        SelectPage(AccountsTab);
        Dispatcher.InvokeAsync(() =>
        {
            if (providerAccounts.TryGetValue(providerId, out var account)) account.BringIntoView();
            registry.Find(providerId)?.FocusAccountView();
        }, DispatcherPriority.Loaded);
    }

    private void OpenProviderFromTaskbar(string providerId)
    {
        Reveal();
        if (!providerCards.TryGetValue(providerId, out var card)) return;
        Dispatcher.InvokeAsync(() => card.BringIntoView(), DispatcherPriority.Loaded);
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
        foreach (var provider in registry.Providers) provider.ClearSensitiveInput();
        Hide();
    }

    private void Navigate(object sender, RoutedEventArgs e) => SelectPage((RadioButton)sender);

    private void SelectPage(RadioButton page)
    {
        page.IsChecked = true;
        Overview.Visibility = page == HomeTab ? Visibility.Visible : Visibility.Collapsed;
        Accounts.Visibility = page == AccountsTab ? Visibility.Visible : Visibility.Collapsed;
        Preferences.Visibility = page == SettingsTab ? Visibility.Visible : Visibility.Collapsed;
        TaskbarPage.Visibility = page == TaskbarTab ? Visibility.Visible : Visibility.Collapsed;
        InfoPage.Visibility = page == AboutTab ? Visibility.Visible : Visibility.Collapsed;
        Heading.Text = (string)page.Content;
        if (page != AccountsTab)
            foreach (var provider in registry.Providers) provider.ClearSensitiveInput();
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
        Providers.Columns = Shortcuts.Columns = Accounts.Columns = columns;
    }

    private void OpenAccounts(object sender, RoutedEventArgs e) => SelectPage(AccountsTab);

    private void OpenTaskbar(object sender, RoutedEventArgs e) => SelectPage(TaskbarTab);

    private void OpenSettings(object sender, RoutedEventArgs e) => SelectPage(SettingsTab);

    internal void ThemeChanged() => Render();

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
        Period.ItemsSource = new[] { T("Last 7 days", "За 7 дней"), T("Last 30 days", "За 30 дней") };
        Period.SelectedIndex = options.Days == 7 ? 0 : 1;
        LocalizeUpdate();
        TaskbarTab.Content = T("Taskbar", "Панель задач");
        SettingsSummary.Text = T("Language, startup, notifications", "Язык, автозапуск, уведомления");
        IntervalHint.Text = T("How often usage is checked", "Как часто проверяется расход");
        PinHint.Text = T("A compact meter next to your apps", "Компактный индикатор рядом с приложениями");
        ProviderHint.Text = T("What the meter shows", "Что показывает индикатор");
        RemainingHint.Text = T("Available share instead of used", "Доступная доля вместо израсходованной");
        AlertsHint.Text = T("Windows notifications near the limit", "Уведомления Windows при приближении к лимиту");
        StartupLabel.Text = T("Start minimized at sign-in", "Запускать в трее при входе в Windows");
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
        PinLabel.Text = T("Show on the taskbar", "Показывать на панели задач");
        Pin.IsChecked = options.Pin;
        Placement.Visibility = options.Pin ? Visibility.Visible : Visibility.Collapsed;
        ProviderLabel.Text = T("Services", "Сервисы");
        UpdateProviderToggles();
        RemainingLabel.Text = T("Show remaining quota", "Показывать остаток лимита");
        Remaining.IsChecked = options.Remaining;
        ManualLabel.Text = T("Choose position manually", "Выбрать положение вручную");
        Manual.IsChecked = options.Position.HasValue;
        BarPosition.Visibility = options.Position.HasValue ? Visibility.Visible : Visibility.Collapsed;
        BarPosition.Value = options.Position ?? 0;
        System.Windows.Automation.AutomationProperties.SetName(BarPosition, T("Taskbar position", "Положение на панели задач"));
        AlertsLabel.Text = T("Notify at 80%, 90% and 100%", "Уведомлять при 80%, 90% и 100%");
        Alerts.IsChecked = options.Alerts;
        foreach (var (control, label) in new (FrameworkElement, TextBlock)[] { (Startup, StartupLabel), (Pin, PinLabel),
            (Remaining, RemainingLabel), (Manual, ManualLabel), (Alerts, AlertsLabel) })
            System.Windows.Automation.AutomationProperties.SetName(control, label.Text);
        UpdateAccountViews();
        VersionText.Text = "v" + typeof(App).Assembly.GetName().Version?.ToString(3);
        LicenseTitle.Text = T("Open source licenses", "Лицензии открытого ПО");
        if (LicenseRows.Children.Count == 0) AddLicenses();
        About.Text = $"Windows  ·  {VersionText.Text}";
        var names = string.Join(", ", registry.Providers.Select(provider => provider.Title));
        var about = T($"Track usage for {names} from your Windows taskbar. AI Usage is an independent app and is not affiliated with the services it monitors.",
            $"Следите за лимитами и расходом {names} на панели задач Windows. AI Usage — независимое приложение, не связанное с сервисами, которые оно отслеживает.");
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
        Heading.Text = (string)new[] { HomeTab, AccountsTab, TaskbarTab, SettingsTab, AboutTab }
            .First(tab => tab.IsChecked == true).Content;
        ready = true;
    }

    private void UpdateProviderToggles()
    {
        int visible = registry.Providers.Count(provider => options.ShowsProvider(provider.Id));
        foreach (var provider in registry.Providers)
        {
            if (!providerToggles.TryGetValue(provider.Id, out var toggle)) continue;
            bool shows = options.ShowsProvider(provider.Id);
            toggle.IsChecked = shows;
            toggle.IsEnabled = !(shows && visible == 1);
        }
    }

    private void UpdateAccountViews()
    {
        foreach (var provider in registry.Providers) provider.UpdateAccountView(options.Russian, demo);
    }

    private void ProviderToggleClick(object sender, RoutedEventArgs e)
    {
        if (!ready || sender is not CheckBox { Tag: string providerId } toggle) return;
        var next = options.SetProviderVisible(providerId, toggle.IsChecked == true);
        if (!registry.Providers.Any(provider => next.ShowsProvider(provider.Id)))
        {
            toggle.IsChecked = true;
            UpdateProviderToggles();
            return;
        }
        options = next;
        Save();
        UpdateProviderToggles();
        Render();
        PositionMeter();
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
        if (!Accounts.IsVisible || Accounts.Children.Count != providerAccounts.Count ||
            Accounts.Children.OfType<FrameworkElement>().Any(account => !account.IsVisible))
            throw new InvalidOperationException("Accounts");
        ShowAbout();
        UpdateLayout();
        if (LicenseRows.Children.Count < 5 || !File.Exists(Path.Combine(AppContext.BaseDirectory, "AI-Usage-LICENSE.txt")))
            throw new InvalidOperationException("Missing license information");
        if (!AboutIcon.IsVisible || Math.Abs(AboutIcon.ActualWidth - 64) > 1 || Math.Abs(AboutIcon.ActualHeight - 64) > 1)
            throw new InvalidOperationException("About icon layout failed");
        AppMark.VerifyEdges();
        SelectPage(SettingsTab);
        UpdateLayout();
        if (!Preferences.IsVisible) throw new InvalidOperationException("Settings");
        SelectPage(TaskbarTab);
        UpdateLayout();
        if (!TaskbarPage.IsVisible || ProviderToggles.Children.Count != registry.Providers.Count)
            throw new InvalidOperationException("Settings");
        if (registry.Providers.Any(provider => !providerToggles.TryGetValue(provider.Id, out var toggle) ||
            toggle.IsChecked != options.ShowsProvider(provider.Id)))
            throw new InvalidOperationException("Provider settings");
        LanguageChoice.SelectedIndex = 1 - LanguageChoice.SelectedIndex;
        SelectPage(HomeTab);
        UpdateLayout();
        var cards = registry.Providers.Select(provider => providerCards[provider.Id]).ToArray();
        if (Providers.Columns == 2 && cards.Length > 1 &&
            cards[0].TranslatePoint(new Point(), this).X >= cards[1].TranslatePoint(new Point(), this).X)
            throw new InvalidOperationException("Horizontal layout");
        if (!Overview.IsVisible || cards.Any(card => !card.IsVisible) ||
            registry.Providers.Any(provider => provider.State.Status != Status.Demo))
            throw new InvalidOperationException("Usage view");
        PageContent.MaxWidth = 390;
        UpdateLayout();
        if (Providers.Columns != 1 || (cards.Length > 1 &&
            cards[0].TranslatePoint(new Point(), this).Y >= cards[1].TranslatePoint(new Point(), this).Y))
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
        foreach (var provider in registry.Providers) provider.ClearTotals();
        Render();
        Save();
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
        var visible = registry.Providers.Where(provider => options.ShowsProvider(provider.Id)).ToArray();
        DockStatus.Text = !options.Pin ? T("Available in the system tray.", "Доступно в трее.")
            : !attached ? dock.Detail
            : string.Join(" · ", visible.Select(provider => provider.TaskbarDescription(options.Russian)));
    }

    public void RefreshRequested()
    {
        if (disposed) return;
        _ = RefreshAsync();
    }

    public void ProviderChanged(string providerId)
    {
        if (disposed) return;
        string prefix = providerId + "/";
        foreach (var key in thresholds.Keys.Where(key => key.StartsWith(prefix, StringComparison.Ordinal)).ToArray())
            thresholds.Remove(key);
        Render();
    }

    public void ShowOverview()
    {
        if (disposed) return;
        SelectPage(HomeTab);
    }

    private async Task RefreshAsync()
    {
        if (disposed) return;
        if (updating) { pending = true; return; }
        updating = true;
        Refresh.IsEnabled = false;
        UpdateAccountViews();
        Footer.Text = T("Refreshing…", "Обновление…");
        int days = options.Days;
        var ct = lifetime.Token;
        try
        {
            await registry.RefreshAsync(days, demo, ct,
                provider =>
                {
                    if (disposed) return;
                    if (Dispatcher.CheckAccess()) Render();
                    else Dispatcher.InvokeAsync(Render);
                },
                provider => !disposed && days == options.Days && !ct.IsCancellationRequested);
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
                UpdateAccountViews();
                if (pending) { pending = false; await RefreshAsync(); }
            }
        }
    }

    private void Render()
    {
        if (disposed) return;
        var now = DateTimeOffset.Now;
        foreach (var provider in registry.Providers)
        {
            if (providerCards.TryGetValue(provider.Id, out var card))
                card.Render(provider.CreateCardModel(now, options.Russian, demo), options.Russian);
            provider.UpdateAccountView(options.Russian, demo);
        }
        if (demo) AccountSummary.Text = T("Sample data", "Примеры данных");
        else
        {
            var parts = registry.Providers.Select(provider => provider.OverviewSummary(options.Russian, demo))
                .Where(value => !string.IsNullOrWhiteSpace(value)).ToArray();
            AccountSummary.Text = parts.Length == 0
                ? T("Manage connections", "Управление подключениями")
                : string.Join(" · ", parts);
        }
        nextExpiry = registry.NextExpiry(now);
        var entries = registry.Providers
            .Where(provider => options.ShowsProvider(provider.Id))
            .Select(provider => provider.CreateTaskbarEntry(now, options.Russian, options.Remaining, demo))
            .Where(entry => entry != null)
            .Select(entry => entry!)
            .ToArray();
        var readout = TaskbarReadout.Create(entries, options.Russian, options.Remaining);
        tray.Text = (demo ? "Demo · " : "") + readout.Tooltip;
        var peak = readout.Peak;
        TaskbarItemInfo ??= new TaskbarItemInfo();
        TaskbarItemInfo.Description = readout.Tooltip;
        TaskbarItemInfo.ProgressState = !options.Pin || peak == null ? TaskbarItemProgressState.None
            : peak >= 100 ? TaskbarItemProgressState.Error
            : peak >= 80 ? TaskbarItemProgressState.Paused : TaskbarItemProgressState.Normal;
        TaskbarItemInfo.ProgressValue = Math.Min(1, (peak ?? 0) / 100);
        dock.Render(readout);
        foreach (var provider in registry.Providers)
        {
            foreach (var alert in provider.Alerts(now, options.Russian))
            {
                string key = provider.Id + "/" + alert.Key;
                if (!thresholds.TryGetValue(key, out var threshold))
                    thresholds[key] = threshold = new Threshold();
                if (threshold.Crossed(alert.Value) && options.Alerts && !demo)
                    tray.ShowBalloonTip(5000, "AI Usage", $"{alert.Name} · {alert.Value!.Percent} " + T("used", "использовано"), Forms.ToolTipIcon.Info);
            }
        }
        var storageError = registry.Providers.Select(provider => provider.StorageFailureMessage(options.Russian))
            .FirstOrDefault(message => !string.IsNullOrEmpty(message));
        Footer.Text = saveFailed ? T("Could not save settings", "Не удалось сохранить настройки")
            : storageError ?? (demo ? T("Demo · Sample data", "Демо · Примеры данных")
            : checkedAt == null ? T("Checking…", "Проверка…")
            : T("Checked at ", "Проверено в ") + checkedAt.Value.ToString("HH:mm"));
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
                        Text = File.ReadAllText(path),
                        IsReadOnly = true,
                        TextWrapping = TextWrapping.Wrap,
                        MaxHeight = 220,
                        VerticalScrollBarVisibility = ScrollBarVisibility.Auto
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