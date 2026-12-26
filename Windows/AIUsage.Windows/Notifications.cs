using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace AIUsage.Desktop;

public partial class MainWindow
{
    private readonly List<ToastMessage> waiting = new();
    private DispatcherTimer? waitingTimer;

    private double[] Levels() => new[] { (80.0, options.Skip80), (90.0, options.Skip90), (100.0, options.Skip100) }
        .Where(x => !x.Item2).Select(x => x.Item1).ToArray();

    private void Notify(ToastMessage message)
    {
        waiting.RemoveAll(x => x.Title == message.Title);
        waiting.Add(message);
        if (waitingTimer == null)
        {
            waitingTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(20) };
            waitingTimer.Tick += (_, _) => ShowWaiting();
        }
        waitingTimer.Start();
        ShowWaiting();
    }

    private void ShowWaiting()
    {
        if (disposed || !options.Alerts) waiting.Clear();
        else if (Toast.UserIsBusy) return;
        foreach (var message in waiting) ShowToast(message);
        waiting.Clear();
        waitingTimer?.Stop();
    }

    private DateTime chimed;

    private void ShowToast(ToastMessage message)
    {
        Toast.Show(message, options.ToastScreen, options.ToastPlace ?? 5, options.ToastSeconds ?? 6,
            () => { Reveal(); if (message.Run == null) SelectPage(UsageTab); });
        if (options.Silent || DateTime.UtcNow - chimed < TimeSpan.FromSeconds(1)) return;
        chimed = DateTime.UtcNow;
        Toast.Chime(options.Volume ?? 60);
    }

    private readonly Dictionary<string, Forecast> forecasts = new();
    private readonly Dictionary<string, DateTimeOffset> sent = new();
    private readonly Dictionary<string, (Geometry Icon, string Name, DateTimeOffset Reset)> full = new();
    private DispatcherTimer? soonTimer;

    private bool Once(string key, DateTimeOffset reset)
    {
        if (sent.TryGetValue(key, out var last) && (last - reset).Duration() < TimeSpan.FromMinutes(10)) return false;
        sent[key] = reset;
        return true;
    }

    private System.Globalization.CultureInfo Culture() =>
        System.Globalization.CultureInfo.GetCultureInfo(options.Russian ? "ru-RU" : "en-US");

    private string ResetText(DateTimeOffset? reset)
    {
        if (reset?.ToLocalTime() is not { } at) return "";
        return at.Date == DateTime.Today ? T("Resets at ", "Сброс в ") + at.ToString("t", Culture())
            : T("Resets ", "Сброс ") + at.ToString("g", Culture());
    }

    private string Duration(TimeSpan time) => time.TotalHours >= 1
        ? $"{(int)time.TotalHours} " + T("h ", "ч ") + $"{time.Minutes} " + T("min", "мин")
        : $"{Math.Max(1, (int)time.TotalMinutes)} " + T("min", "мин");

    private void CheckLimit(UsageProvider provider, ProviderAlert alert, Threshold threshold, DateTimeOffset now)
    {
        string key = provider.Id + "/" + alert.Key;
        bool crossed = threshold.Crossed(alert.Value, Levels(), out bool restored);
        if (!forecasts.TryGetValue(key, out var forecast)) forecasts[key] = forecast = new Forecast();
        var left = forecast.Left(alert.Value, now);
        if (alert.Value is not { } limit) return;
        if (limit.Used < 100) full.Remove(key);
        if (!options.Alerts || demo) return;

        void Send(string text) => Notify(new ToastMessage(provider.Icon, alert.Name, text, limit.Used, ResetText(limit.Reset)));
        if (crossed || restored && !options.SkipRestored)
            Send(restored ? T("Limit restored", "Лимит восстановился") : T("Used ", "Израсходовано ") + limit.Percent);
        if (limit.Reset is not { } reset || reset <= now) return;

        int lead = options.ForecastMinutes ?? 60;
        if (!crossed && left is { } time && time.TotalMinutes <= lead && Once(key + "/pace", reset))
            Send(T("Runs out in about ", "Закончится примерно через ") + Duration(time));
        if (!options.SkipWeekly && alert.Key.EndsWith("secondary") && reset - now <= TimeSpan.FromDays(1) &&
            limit.Used < 50 && Once(key + "/unused", reset))
            Send(T("Resets soon, still available: ", "Скоро сброс, ещё доступно ") + $"{100 - limit.Used:0}%");
        if (limit.Used >= 100 && !options.SkipSoon)
        {
            full[key] = (provider.Icon, alert.Name, reset);
            if (soonTimer == null)
            {
                soonTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(30) };
                soonTimer.Tick += (_, _) => RemindSoon();
                soonTimer.Start();
            }
            RemindSoon();
        }
    }

    private void RemindSoon()
    {
        foreach (var (key, item) in full.ToArray())
        {
            var time = item.Reset - DateTimeOffset.Now;
            if (time > TimeSpan.FromMinutes(5)) continue;
            full.Remove(key);
            if (time > TimeSpan.Zero && options.Alerts && !options.SkipSoon && Once(key + "/soon", item.Reset))
                Notify(new ToastMessage(item.Icon, item.Name,
                    T("Resets in ", "Лимит сбросится через ") + Duration(time), 100, ResetText(item.Reset)));
        }
    }

    private void NotifyUpdate(string version)
    {
        if (!options.Alerts || options.SkipUpdate || options.NotifiedVersion == version) return;
        options = options with { NotifiedVersion = version };
        Save();
        Notify(new ToastMessage(Geometry.Parse("M8,0 L12,0 12,9 16,9 10,15 4,9 8,9 Z M2,17 L18,17 18,20 2,20 Z"),
            T("Update available", "Доступно обновление"), "AI Usage " + version, null, "",
            T("Download", "Скачать"), () => { Reveal(); InstallClick(this, new RoutedEventArgs()); }));
    }

    private void BuildNotificationRows()
    {
        NotifyRows.Children.Clear();
        void Row(string label, FrameworkElement control)
        {
            var panel = new DockPanel();
            DockPanel.SetDock(control, Dock.Right);
            control.VerticalAlignment = VerticalAlignment.Center;
            System.Windows.Automation.AutomationProperties.SetName(control, label);
            panel.Children.Add(control);
            panel.Children.Add(new TextBlock { Text = label, VerticalAlignment = VerticalAlignment.Center, TextWrapping = TextWrapping.Wrap });
            NotifyRows.Children.Add(new Border { Style = (Style)FindResource("Row"), Child = panel });
        }
        void Section(string title) => NotifyRows.Children.Add(new TextBlock
        { Text = title, Style = (Style)FindResource("SectionTitle"), Margin = new Thickness(0, 14, 0, 8) });
        void Switch(string label, bool on, Func<Options, bool, Options> change)
        {
            var control = new Wpf.Ui.Controls.ToggleSwitch { IsChecked = on };
            control.Click += (_, _) => { options = change(options, control.IsChecked == true); Save(); };
            Row(label, control);
        }
        void Choice(string label, (string Id, string Name)[] items, string current, Func<Options, string, Options> change)
        {
            var box = new ComboBox { MinWidth = 210 };
            foreach (var item in items) box.Items.Add(new ComboBoxItem { Content = item.Name, Tag = item.Id });
            box.SelectedItem = box.Items.OfType<ComboBoxItem>().FirstOrDefault(x => (string)x.Tag == current);
            box.SelectionChanged += (_, _) =>
            {
                if (box.SelectedItem is ComboBoxItem { Tag: string id }) { options = change(options, id); Save(); }
            };
            Row(label, box);
        }

        Section(T("Appearance and sound", "Показ и звук"));
        var places = new[] { T("Top left", "Сверху слева"), T("Top centre", "Сверху по центру"), T("Top right", "Сверху справа"),
            T("Bottom left", "Снизу слева"), T("Bottom centre", "Снизу по центру"), T("Bottom right", "Снизу справа") };
        Choice(T("Position", "Положение"), places.Select((name, index) => (index.ToString(), name)).ToArray(),
            (options.ToastPlace ?? 5).ToString(), (o, id) => o with { ToastPlace = int.Parse(id) });
        var screens = new List<(string, string)> { ("", T("Primary", "Основной")), ("*", T("All screens", "Все экраны")) };
        screens.AddRange(Forms.Screen.AllScreens.Select((screen, index) => (screen.DeviceName,
            T("Screen ", "Экран ") + $"{index + 1} · {screen.Bounds.Width}×{screen.Bounds.Height}")));
        Choice(T("Screen", "Экран"), screens.ToArray(), options.ToastScreen ?? "",
            (o, id) => o with { ToastScreen = id.Length == 0 ? null : id });
        Choice(T("Stays on screen", "Держать на экране"), new[] { 4, 6, 10, 15 }
                .Select(x => (x.ToString(), x + T(" s", " с"))).ToArray(),
            (options.ToastSeconds ?? 6).ToString(), (o, id) => o with { ToastSeconds = int.Parse(id) });
        Switch(T("Sound", "Звук"), !options.Silent, (o, on) => o with { Silent = !on });
        var volume = new Slider { Minimum = 0, Maximum = 100, Value = options.Volume ?? 60, Width = 210 };
        volume.ValueChanged += (_, _) => { options = options with { Volume = (int)volume.Value }; Save(); };
        Row(T("Volume", "Громкость"), volume);
        Section(T("Thresholds", "Пороги"));
        Switch(T("At 80%", "При 80%"), !options.Skip80, (o, on) => o with { Skip80 = !on });
        Switch(T("At 90%", "При 90%"), !options.Skip90, (o, on) => o with { Skip90 = !on });
        Switch(T("At 100%", "При 100%"), !options.Skip100, (o, on) => o with { Skip100 = !on });
        Switch(T("When a limit is restored", "Когда лимит восстановился"), !options.SkipRestored, (o, on) => o with { SkipRestored = !on });
        Section(T("Forecast and reminders", "Прогноз и напоминания"));
        Choice(T("Warn before a limit runs out", "Предупреждать, что лимит кончается"), new[] { ("0", T("Off", "Выключено")),
                ("30", T("30 minutes ahead", "За 30 минут")), ("60", T("1 hour ahead", "За 1 час")), ("120", T("2 hours ahead", "За 2 часа")) },
            (options.ForecastMinutes ?? 60).ToString(), (o, id) => o with { ForecastMinutes = int.Parse(id) });
        Switch(T("5 minutes before a used-up limit resets", "За 5 минут до сброса исчерпанного лимита"), !options.SkipSoon, (o, on) => o with { SkipSoon = !on });
        Switch(T("Weekly limit resets within a day, over half unused", "Неделя скоро сбросится, а осталось больше половины"), !options.SkipWeekly, (o, on) => o with { SkipWeekly = !on });
        Switch(T("Update available", "Доступно обновление"), !options.SkipUpdate, (o, on) => o with { SkipUpdate = !on });
        var test = new Wpf.Ui.Controls.Button { Content = T("Show a sample", "Показать пробное") };
        test.Click += (_, _) => ShowToast(new ToastMessage(registry.Providers[registry.Providers.Count - 1].Icon,
            "Claude · " + T("5 hours", "5 часов"), T("90% used", "Израсходовано 90%"), 90, T("This is a sample", "Это пробное уведомление")));
        Row(T("Check", "Проверка"), test);
    }
}