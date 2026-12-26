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
    private readonly ContextMenu menu = new();
    private readonly MenuItem muteItem = new();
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
    private readonly ComboBox[] slotBoxes = new ComboBox[3];
    private readonly TextBlock[] slotLabels = new TextBlock[3];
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
        App.ApplyTheme(options.Theme);
        registry = AppProviders.Create(http, demo);
        if (!registry.Providers.Any(provider => options.ShowsProvider(provider.Id)))
            options = options with { HiddenProviderIds = [] };
        Width = Math.Clamp(SystemParameters.WorkArea.Width - 16, MinWidth, Width);
        Height = Math.Clamp(SystemParameters.WorkArea.Height - 16, MinHeight, Height);
        BuildProviderViews();
        BuildSlotRows();
        Refresh.Visibility = Visibility.Collapsed;
        dock = new TaskbarWidget(_ => ToggleFlyout(), providerId => registry.Find(providerId)?.Icon);
        using var resource = Application.GetResourceStream(new Uri("AIUsage.ico", UriKind.Relative))!.Stream;
        using var loaded = new System.Drawing.Icon(resource, 32, 32);
        icon = (System.Drawing.Icon)loaded.Clone();
        foreach (var action in new Action[] { Reveal, OpenRepository, ReportProblem })
        {
            var item = new MenuItem();
            item.Click += (_, _) => action();
            menu.Items.Add(item);
        }
        // Same switch as on the Notifications page.
        muteItem.Click += (_, _) =>
        {
            Alerts.IsChecked = !options.Alerts;
            OptionsChanged(this, new RoutedEventArgs());
        };
        menu.Items.Insert(1, muteItem);
        menu.Items.Add(new Separator());
        var quit = new MenuItem();
        quit.Click += (_, _) => Application.Current.Shutdown();
        menu.Items.Add(quit);
        tray = new Forms.NotifyIcon { Icon = icon, Text = "AI Usage", Visible = !smoke };
        tray.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) Reveal(); };
        tray.MouseUp += (_, e) => { if (e.Button == Forms.MouseButtons.Right) ShowTrayMenu(); };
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

            if (provider.CreateAccountView(this) is FrameworkElement account)
            {
                providerAccounts[provider.Id] = account;
                Accounts.Children.Add(account);
            }
        }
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

    private Flyout? flyout;
    private DateTime flyoutClosed;

    private void ToggleFlyout()
    {
        if (flyout != null) { flyout.Close(); return; }
        // A click on the meter first deactivates the open panel; do not reopen it at once.
        if (disposed || DateTime.UtcNow - flyoutClosed < TimeSpan.FromMilliseconds(300)) return;
        var now = DateTimeOffset.Now;
        var meters = Meters().ToArray();
        var rows = SelectedSlots().Select(key => meters.First(meter => meter.Key == key)).Select(meter =>
        {
            var limit = meter.Provider.MeterLimit(meter.Kind, now);
            var value = TaskbarReadout.Percent(limit, meter.Kind == "quota" ? "F1" : "F0", options.Russian, options.Remaining);
            var reset = limit?.Reset is DateTimeOffset at
                ? T("Resets ", "Сброс ") + at.ToLocalTime().ToString("g",
                    System.Globalization.CultureInfo.GetCultureInfo(options.Russian ? "ru-RU" : "en-US"))
                : T("Reset time unknown", "Время сброса неизвестно");
            return new FlyoutRow(meter.Name, value, limit?.Used, reset);
        }).ToArray();
        var panel = new Flyout(rows, T("Open app", "Открыть приложение"), Reveal);
        panel.Closed += (_, _) => { flyout = null; flyoutClosed = DateTime.UtcNow; };
        flyout = panel;
        panel.ShowAtPointer();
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
        Refresh.Visibility = page == UsageTab ? Visibility.Visible : Visibility.Collapsed;
        Usage.Visibility = page == UsageTab ? Visibility.Visible : Visibility.Collapsed;
        NotifyPage.Visibility = page == NotifyTab ? Visibility.Visible : Visibility.Collapsed;
        TaskbarPage.Visibility = page == TaskbarTab ? Visibility.Visible : Visibility.Collapsed;
        InfoPage.Visibility = page == AboutTab ? Visibility.Visible : Visibility.Collapsed;
        Heading.Text = (string)page.Content;
        if (page != AccountsTab)
            foreach (var provider in registry.Providers) provider.ClearSensitiveInput();
        PageScroll.ScrollToTop();
    }

    private void ToggleMenu(object sender, RoutedEventArgs e)
    {
        SetRail(!railOpen);
    }

    private bool railOpen;

    private void SetRail(bool open)
    {
        railOpen = open;
        // Starts from the current width, so a second click reverses smoothly.
        Rail.BeginAnimation(WidthProperty, new System.Windows.Media.Animation.DoubleAnimation(
            open ? 166 : 56, TimeSpan.FromMilliseconds(220))
        {
            EasingFunction = new System.Windows.Media.Animation.CubicEase
            { EasingMode = System.Windows.Media.Animation.EasingMode.EaseOut }
        });
    }

    private void LayoutChanged(object sender, SizeChangedEventArgs e)
    {
        if (!e.WidthChanged) return;
        if (ActualWidth < 610 && railOpen) SetRail(false);
        ExpandMenu.IsEnabled = ActualWidth >= 610;
        int columns = e.NewSize.Width >= 724 ? 2 : 1;
        Providers.Columns = Shortcuts.Columns = Accounts.Columns = columns;
    }

    private void OpenNotifications(object sender, RoutedEventArgs e) => SelectPage(NotifyTab);

    private void OpenAccounts(object sender, RoutedEventArgs e) => SelectPage(AccountsTab);

    private void OpenTaskbar(object sender, RoutedEventArgs e) => SelectPage(TaskbarTab);

    private void OpenSettings(object sender, RoutedEventArgs e) => SelectPage(SettingsTab);

    internal void ThemeChanged()
    {
        App.ApplyTheme(options.Theme);
        Render();
    }

    private void OpenUsage(object sender, RoutedEventArgs e) => SelectPage(UsageTab);

    private void Localize()
    {
        ready = false;
        Title = demo ? T("AI Usage · Demo", "AI Usage · Демо") : "AI Usage";
        Refresh.ToolTip = T("Refresh", "Обновить");
        System.Windows.Automation.AutomationProperties.SetName(Refresh, (string)Refresh.ToolTip);
        HomeTab.Content = T("Overview", "Главная");
        AccountsTab.Content = T("Accounts", "Аккаунты");
        SettingsTab.Content = T("System", "Система");
        AboutTab.Content = T("About", "О приложении");
        ExpandMenu.ToolTip = T("Toggle navigation", "Развернуть или свернуть меню");
        System.Windows.Automation.AutomationProperties.SetName(ExpandMenu, (string)ExpandMenu.ToolTip);
        PeriodLabel.Text = T("Limits and usage", "Лимиты и расход");
        ControlsTitle.Text = T("Control panel", "Панель управления");
        Period.ItemsSource = new[] { T("Last 7 days", "За 7 дней"), T("Last 30 days", "За 30 дней") };
        Period.SelectedIndex = options.Days == 7 ? 0 : 1;
        LocalizeUpdate();
        TaskbarTab.Content = T("Widget", "Виджет");
        LookTitle.Text = T("Appearance", "Внешний вид");
        StartTitle.Text = T("Startup and tray", "Запуск и трей");
        MonitorTitle.Text = T("Monitoring", "Мониторинг");
        ExitTitle.Text = T("Exit", "Выход");
        QuitLabel.Text = T("Close the app completely", "Полностью закрыть приложение");
        ValuesTitle.Text = T("Values", "Показатели");
        PlaceTitle.Text = T("Placement", "Расположение");
        Coffee.Content = T("☕  Buy me a coffee", "☕  Купить мне кофе");
        StarText.Text = T("Like the app? Give it a star on GitHub.", "Нравится приложение? Поставьте звёздочку на GitHub.");
        Star.Content = T("GitHub repository  ↗", "Репозиторий GitHub  ↗");
        SettingsSummary.Text = T("Language, startup, notifications", "Язык, автозапуск, уведомления");
        IntervalHint.Text = T("How often usage is checked", "Как часто проверяется расход");
        PinHint.Text = T("A compact meter next to your apps", "Компактный индикатор рядом с приложениями");
        RemainingHint.Text = T("Available share instead of used", "Доступная доля вместо израсходованной");
        AlertsHint.Text = T("Cards on top of other windows", "Карточки поверх остальных окон");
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
        UpdateSlots();
        RemainingLabel.Text = T("Show remaining quota", "Показывать остаток лимита");
        Remaining.IsChecked = options.Remaining;
        ManualLabel.Text = T("Position on the taskbar", "Положение на панели задач");
        var places = new[] { T("Left", "Слева"), T("Right", "Справа"), T("Manual", "Вручную") };
        for (int index = 0; index < places.Length; index++) ((ComboBoxItem)PositionChoice.Items[index]).Content = places[index];
        PositionChoice.SelectedIndex = options.Position.HasValue ? 2 : options.AlignRight ? 1 : 0;
        BarPosition.Visibility = options.Position.HasValue ? Visibility.Visible : Visibility.Collapsed;
        BarPosition.Value = options.Position ?? 0;
        System.Windows.Automation.AutomationProperties.SetName(BarPosition, T("Taskbar position", "Положение на панели задач"));
        AlertsLabel.Text = T("Limit notifications", "Уведомления о лимитах");
        NotifyTab.Content = T("Notifications", "Уведомления");
        BuildNotificationRows();
        Alerts.IsChecked = options.Alerts;
        UsageTab.Content = T("Limits", "Лимиты");
        BannerText.Text = T("Cursor, Codex and Claude Code limits on your taskbar", "Лимиты Cursor, Codex и Claude Code на панели задач");
        MainScreenLabel.Text = T("Main monitor", "Основной монитор");
        ThemeLabel.Text = T("App theme", "Тема приложения");
        ScreenLabel.Text = T("Taskbar meter screen", "Экран с индикатором");
        TrayLabel.Text = T("Hide tray icon", "Скрыть значок в трее");
        var themes = new[] { T("As in Windows", "Как в Windows"), T("Light", "Светлая"), T("Dark", "Тёмная") };
        for (int index = 0; index < themes.Length; index++) ((ComboBoxItem)ThemeChoice.Items[index]).Content = themes[index];
        ThemeChoice.SelectedIndex = options.Theme switch { "light" => 1, "dark" => 2, _ => 0 };
        UpdateScreens();
        HideTray.IsChecked = options.HideTray;
        ApplyTray();
        System.Windows.Automation.AutomationProperties.SetName(HideTray, TrayLabel.Text);
        foreach (var (control, label) in new (FrameworkElement, TextBlock)[] { (Startup, StartupLabel), (Pin, PinLabel),
            (Remaining, RemainingLabel), (PositionChoice, ManualLabel), (Alerts, AlertsLabel) })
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
        var labels = new[] { T("Settings", "Настройки"), T("Repository", "Репозиторий"),
            T("Report a problem", "Сообщить об ошибке"), T("Quit AI Usage", "Закрыть AI Usage") };
        var entries = menu.Items.OfType<MenuItem>().Where(item => item != muteItem).ToArray();
        for (int index = 0; index < entries.Length; index++) entries[index].Header = labels[index];
        muteItem.Header = options.Alerts ? T("Turn notifications off", "Выключить уведомления")
            : T("Turn notifications on", "Включить уведомления");
        ReportBug.Content = T("Report a problem", "Сообщить об ошибке");
        Heading.Text = (string)new[] { HomeTab, UsageTab, AccountsTab, TaskbarTab, NotifyTab, SettingsTab, AboutTab }
            .First(tab => tab.IsChecked == true).Content;
        ready = true;
    }

    private void BuildSlotRows()
    {
        for (int index = 0; index < slotBoxes.Length; index++)
        {
            var box = new ComboBox { MinWidth = 210, VerticalAlignment = VerticalAlignment.Center };
            box.SelectionChanged += SlotChanged;
            DockPanel.SetDock(box, Dock.Right);
            var label = new TextBlock { VerticalAlignment = VerticalAlignment.Center };
            var content = new DockPanel();
            content.Children.Add(box);
            content.Children.Add(label);
            SlotRows.Children.Add(new Border { Style = (Style)FindResource("Row"), Child = content });
            slotBoxes[index] = box;
            slotLabels[index] = label;
        }
    }

    private IEnumerable<(string Key, UsageProvider Provider, string Kind, string Name)> Meters() =>
        registry.Providers.SelectMany(provider => provider.MeterKinds(options.Russian)
            .Select(meter => (provider.Id + "/" + meter.Kind, provider, meter.Kind, provider.Title + " · " + meter.Name)));

    private string[] SelectedSlots()
    {
        var meters = Meters().ToArray();
        var chosen = (options.Slots ?? []).Where(key => meters.Any(meter => meter.Key == key)).Distinct().Take(3).ToArray();
        if (chosen.Length > 0) return chosen;
        // Before the first choice: the main limit of every service that was visible.
        return registry.Providers.Where(provider => options.ShowsProvider(provider.Id))
            .Select(provider => provider.Id + "/" + provider.MeterKinds(options.Russian).First().Kind).Take(3).ToArray();
    }

    private void UpdateSlots()
    {
        bool wasReady = ready;
        ready = false;
        var chosen = SelectedSlots();
        var meters = Meters().ToArray();
        for (int index = 0; index < slotBoxes.Length; index++)
        {
            var box = slotBoxes[index];
            var current = index < chosen.Length ? chosen[index] : "";
            box.Items.Clear();
            if (index > 0) box.Items.Add(new ComboBoxItem { Content = T("Hidden", "Не показывать"), Tag = "" });
            foreach (var meter in meters)
                box.Items.Add(new ComboBoxItem
                {
                    Content = meter.Name,
                    Tag = meter.Key,
                    IsEnabled = meter.Key == current || !chosen.Contains(meter.Key)
                });
            box.SelectedItem = box.Items.OfType<ComboBoxItem>().First(item => (string)item.Tag == current);
            box.IsEnabled = index <= chosen.Length;
            slotLabels[index].Text = T("Value ", "Показатель ") + (index + 1);
            System.Windows.Automation.AutomationProperties.SetName(box, slotLabels[index].Text);
        }
        ready = wasReady;
    }

    private void SlotChanged(object sender, SelectionChangedEventArgs e)
    {
        if (!ready) return;
        options = options with
        {
            Slots = slotBoxes.Select(box => (box.SelectedItem as ComboBoxItem)?.Tag as string)
                .Where(key => !string.IsNullOrEmpty(key)).Select(key => key!).ToArray()
        };
        Save();
        // Rebuild the lists after WPF has finished handling this selection.
        Dispatcher.InvokeAsync(() =>
        {
            UpdateSlots();
            Render();
            PositionMeter();
        });
    }

    // One taskbar segment per service, with its values in slot order.
    private TaskbarEntry[] SlotEntries(DateTimeOffset now)
    {
        var meters = Meters().ToArray();
        return SelectedSlots().Select(key => meters.First(meter => meter.Key == key))
            .GroupBy(meter => meter.Provider)
            .Select(group =>
            {
                var values = group.Select(meter =>
                {
                    var limit = meter.Provider.MeterLimit(meter.Kind, now);
                    var text = TaskbarReadout.Percent(limit, meter.Kind == "quota" ? "F1" : "F0",
                        options.Russian, options.Remaining);
                    return (Text: text, Hint: meter.Name + " " + text, limit?.Used);
                }).ToArray();
                return new TaskbarEntry(group.Key.Id, string.Join(" · ", values.Select(x => x.Text)),
                    string.Join(" / ", values.Select(x => x.Hint)), values.Max(x => x.Used));
            }).ToArray();
    }

    private void UpdateAccountViews()
    {
        foreach (var provider in registry.Providers) provider.UpdateAccountView(options.Russian, demo);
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
        SelectPage(NotifyTab);
        UpdateLayout();
        var controls = NotifyRows.Children.OfType<Border>().Select(row => row.Child)
            .OfType<DockPanel>().Select(panel => panel.Children[0]).ToArray();
        var choices = controls.OfType<ComboBox>().ToArray();
        var switches = controls.OfType<Wpf.Ui.Controls.ToggleSwitch>().ToArray();
        if (!NotifyPage.IsVisible || Alerts.IsChecked != options.Alerts ||
            choices.Length != 4 || choices.Any(box => box.SelectedItem == null) ||
            switches.Length != 8 || switches.Any(toggle => toggle.IsChecked == null))
            throw new InvalidOperationException("Notification settings");
        for (int cycle = 0; cycle < 2; cycle++)
        {
            ScheduleReminder("smoke", Geometry.Empty, "sample", DateTimeOffset.Now.AddHours(1));
            if (soonTimer?.IsEnabled != true) throw new InvalidOperationException("Reminder timer stopped");
            ScheduleReminder("smoke", Geometry.Empty, "sample", DateTimeOffset.Now.AddMinutes(-1));
            if (soonTimer.IsEnabled || full.Count != 0) throw new InvalidOperationException("Reminder not cleared");
        }
        SelectPage(TaskbarTab);
        UpdateLayout();
        if (!TaskbarPage.IsVisible || SlotRows.Children.Count != slotBoxes.Length ||
            slotBoxes.Any(box => box.SelectedItem == null))
            throw new InvalidOperationException("Taskbar settings");
        LanguageChoice.SelectedIndex = 1 - LanguageChoice.SelectedIndex;
        SelectPage(UsageTab);
        UpdateLayout();
        var cards = registry.Providers.Select(provider => providerCards[provider.Id]).ToArray();
        if (Providers.Columns == 2 && cards.Length > 1 &&
            cards[0].TranslatePoint(new Point(), this).X >= cards[1].TranslatePoint(new Point(), this).X)
            throw new InvalidOperationException("Horizontal layout");
        if (!Usage.IsVisible || cards.Any(card => !card.IsVisible) ||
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
            Theme = ThemeChoice.SelectedIndex switch { 1 => "light", 2 => "dark", _ => null },
            Screen = (ScreenChoice.SelectedItem as ComboBoxItem)?.Tag is string { Length: > 0 } screen ? screen : null,
            HideTray = HideTray.IsChecked == true,
            MainScreen = (MainScreenChoice.SelectedItem as ComboBoxItem)?.Tag is string { Length: > 0 } main ? main : null,
            Remaining = Remaining.IsChecked == true,
            Position = PositionChoice.SelectedIndex == 2 ? options.Position ?? (options.AlignRight ? 100 : 0) : null,
            AlignRight = PositionChoice.SelectedIndex == 1,
            Alerts = Alerts.IsChecked == true
        };
        Save();
        App.ApplyTheme(options.Theme);
        Localize();
        Render();
        PositionMeter();
    }

    private void ApplyTray()
    {
        dock.ScreenName = options.Screen ?? MainScreen();
        tray.Visible = !options.HideTray;
    }

    // Device name of the monitor chosen as main in System, or the Windows primary one.
    private string MainScreen() => Forms.Screen.AllScreens.FirstOrDefault(s => s.DeviceName == options.MainScreen)?.DeviceName
        ?? Forms.Screen.PrimaryScreen!.DeviceName;

    private (string Id, string Name)[] Screens() => Forms.Screen.AllScreens.Select((screen, index) => (screen.DeviceName,
        T("Screen ", "Экран ") + $"{index + 1} · {screen.Bounds.Width}×{screen.Bounds.Height}")).ToArray();

    // "Main" plus every other monitor. A saved monitor that is unplugged stays listed.
    private (string Id, string Name)[] ScreenOptions(string? saved)
    {
        var list = new List<(string Id, string Name)> { ("", T("Main", "Основной")) };
        list.AddRange(Screens().Where(x => x.Id != MainScreen()));
        if (saved is { Length: > 0 } && saved != "*" && Screens().All(x => x.Id != saved))
            list.Add((saved, T("Disconnected screen", "Отключённый экран")));
        return list.ToArray();
    }

    private void UpdateScreens()
    {
        var all = new List<(string Id, string Name)> { ("", T("As in Windows", "Как в Windows")) };
        all.AddRange(Screens());
        Fill(MainScreenChoice, all.ToArray(), options.MainScreen ?? "");
        Fill(ScreenChoice, ScreenOptions(options.Screen), options.Screen ?? "");
    }

    private static void Fill(ComboBox box, (string Id, string Name)[] items, string selected)
    {
        if (!box.Items.OfType<ComboBoxItem>().Select(item => (string)item.Tag).SequenceEqual(items.Select(x => x.Id)))
        {
            box.Items.Clear();
            foreach (var item in items) box.Items.Add(new ComboBoxItem { Tag = item.Id });
        }
        for (int index = 0; index < items.Length; index++) ((ComboBoxItem)box.Items[index]).Content = items[index].Name;
        // A choice that now equals the main monitor, or is not listed, shows as the first entry.
        box.SelectedItem = box.Items.OfType<ComboBoxItem>().FirstOrDefault(item => (string)item.Tag == selected) ?? box.Items[0];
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
        attached = options.Pin ? dock.Position(options.Position, options.Russian, options.AlignRight) : dock.Hide();
        MeterDetail.Text = !attached ? dock.Detail : options.Position.HasValue
            ? T("Manual position", "Положение выбрано вручную")
            : options.AlignRight ? T("Next to the tray", "Рядом с треем")
            : T("Leftmost free space", "У левого края панели задач");
        MeterDetail.ToolTip = dock.Detail;
        var chosen = SelectedSlots();
        DockStatus.Text = !options.Pin ? T("Available in the system tray.", "Доступно в трее.")
            : !attached ? dock.Detail
            : string.Join(", ", Meters().Where(meter => chosen.Contains(meter.Key)).Select(meter => meter.Name));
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
        var entries = SlotEntries(now);
        var readout = TaskbarReadout.Create(entries, options.Russian, options.Remaining);
        tray.Text = (demo ? "Demo · " : "") + readout.Tooltip;
        dock.Render(readout);
        foreach (var provider in registry.Providers)
        {
            foreach (var alert in provider.Alerts(now, options.Russian))
            {
                string key = provider.Id + "/" + alert.Key;
                if (!thresholds.TryGetValue(key, out var threshold))
                    thresholds[key] = threshold = new Threshold();
                CheckLimit(provider, alert, threshold, now);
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

    private void ShowTrayMenu()
    {
        if (disposed) return;
        // As for any tray menu, a window of this app must be in the foreground before it opens,
        // otherwise it closes at once or ignores outside clicks. A hidden window is enough.
        var owner = new System.Windows.Interop.WindowInteropHelper(this).EnsureHandle();
        Windows.Win32.PInvoke.SetForegroundWindow(new Windows.Win32.Foundation.HWND(owner));
        // Open after the tray click has been fully processed.
        Dispatcher.BeginInvoke(() =>
        {
            menu.Placement = System.Windows.Controls.Primitives.PlacementMode.MousePoint;
            menu.IsOpen = true;
        }, DispatcherPriority.ApplicationIdle);
    }

    private void OpenRepository() => OpenUrl("https://github.com/s1mba121/AIUsageMonitor", "GitHub");

    private void ReportProblem() => OpenUrl("https://github.com/s1mba121/AIUsageMonitor/issues/new", "GitHub");

    private void ReportClick(object sender, RoutedEventArgs e) => ReportProblem();

    private void CoffeeClick(object sender, RoutedEventArgs e) => OpenUrl("https://ko-fi.com/H0H62CXLEN", "Ko-fi");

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
        if (disposed) return;
        disposed = true;
        soonTimer?.Stop();
        waitingTimer?.Stop();
        full.Clear();
        waiting.Clear();
        Toast.CloseAll();
        refreshTimer.Stop();
        layoutTimer.Stop();
        updateTimer?.Stop();
        lifetime.Cancel();
        updates?.Dispose();
        flyout?.Close();
        dock.Dispose();
        tray.Visible = false;
        tray.Dispose();
        menu.IsOpen = false;
        icon.Dispose();
        http.Dispose();
        lifetime.Dispose();
    }
}