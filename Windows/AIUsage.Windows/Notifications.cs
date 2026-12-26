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
        Toast.Show(message, options.ToastScreen, options.ToastPlace ?? 5, () => { Reveal(); SelectPage(UsageTab); });
        if (options.Silent || DateTime.UtcNow - chimed < TimeSpan.FromSeconds(1)) return;
        chimed = DateTime.UtcNow;
        Toast.Chime(options.Volume ?? 60);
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

        var places = new[] { T("Top left", "Сверху слева"), T("Top centre", "Сверху по центру"), T("Top right", "Сверху справа"),
            T("Bottom left", "Снизу слева"), T("Bottom centre", "Снизу по центру"), T("Bottom right", "Снизу справа") };
        Choice(T("Position", "Положение"), places.Select((name, index) => (index.ToString(), name)).ToArray(),
            (options.ToastPlace ?? 5).ToString(), (o, id) => o with { ToastPlace = int.Parse(id) });
        var screens = new List<(string, string)> { ("", T("Primary", "Основной")), ("*", T("All screens", "Все экраны")) };
        screens.AddRange(Forms.Screen.AllScreens.Select((screen, index) => (screen.DeviceName,
            T("Screen ", "Экран ") + $"{index + 1} · {screen.Bounds.Width}×{screen.Bounds.Height}")));
        Choice(T("Screen", "Экран"), screens.ToArray(), options.ToastScreen ?? "",
            (o, id) => o with { ToastScreen = id.Length == 0 ? null : id });
        Switch(T("At 80%", "При 80%"), !options.Skip80, (o, on) => o with { Skip80 = !on });
        Switch(T("At 90%", "При 90%"), !options.Skip90, (o, on) => o with { Skip90 = !on });
        Switch(T("At 100%", "При 100%"), !options.Skip100, (o, on) => o with { Skip100 = !on });
        Switch(T("When a limit is restored", "Когда лимит восстановился"), !options.SkipRestored, (o, on) => o with { SkipRestored = !on });
        Switch(T("Sound", "Звук"), !options.Silent, (o, on) => o with { Silent = !on });
        var volume = new Slider { Minimum = 0, Maximum = 100, Value = options.Volume ?? 60, Width = 210 };
        volume.ValueChanged += (_, _) => { options = options with { Volume = (int)volume.Value }; Save(); };
        Row(T("Volume", "Громкость"), volume);
        var test = new Wpf.Ui.Controls.Button { Content = T("Show a sample", "Показать пробное") };
        test.Click += (_, _) => ShowToast(new ToastMessage(registry.Providers[registry.Providers.Count - 1].Icon,
            "Claude · " + T("5 hours", "5 часов"), T("90% used", "Израсходовано 90%"), 90, T("This is a sample", "Это пробное уведомление")));
        Row(T("Check", "Проверка"), test);
    }
}