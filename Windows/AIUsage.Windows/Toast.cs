using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Interop;
using System.Windows.Media.Animation;
using System.Windows.Threading;
using Windows.Win32;
using Windows.Win32.Foundation;
using Windows.Win32.UI.WindowsAndMessaging;
using Forms = System.Windows.Forms;

namespace AIUsage.Desktop;

internal sealed record ToastMessage(Geometry Icon, string Title, string Text, double? Used, string Detail,
    string? Action = null, Action? Run = null);

internal sealed class Toast : Window
{
    private static readonly List<Toast> open = new();
    private readonly DispatcherTimer life = new();
    private readonly TranslateTransform shift = new();
    private readonly Border frame;
    private readonly Forms.Screen screen;
    private readonly int place, slot;
    private bool leaving;

    private Toast(ToastMessage message, Forms.Screen screen, int place, int seconds, Action clicked)
    {
        this.screen = screen;
        this.place = place;
        life.Interval = TimeSpan.FromSeconds(message.Run != null ? Math.Max(seconds, 20) : seconds);
        var taken = open.Where(t => t.screen.DeviceName == screen.DeviceName && t.place == place).Select(t => t.slot).ToHashSet();
        while (taken.Contains(slot)) slot++;
        Title = "AI Usage";
        WindowStyle = WindowStyle.None;
        ResizeMode = ResizeMode.NoResize;
        AllowsTransparency = true;
        Background = System.Windows.Media.Brushes.Transparent;
        ShowInTaskbar = false;
        ShowActivated = false;
        Topmost = true;
        Width = 340;
        Height = message.Action != null ? 140 : 112;

        var icon = new System.Windows.Shapes.Path
        {
            Data = message.Icon,
            Width = 28,
            Height = 28,
            Stretch = Stretch.Uniform,
            VerticalAlignment = VerticalAlignment.Top,
            Margin = new Thickness(0, 2, 12, 0)
        };
        icon.SetResourceReference(System.Windows.Shapes.Shape.FillProperty, "TextFillColorPrimaryBrush");
        var lines = new StackPanel();
        lines.Children.Add(Line(message.Title, 14, "TextFillColorPrimaryBrush", FontWeights.SemiBold));
        lines.Children.Add(Line(message.Text, 13, "TextFillColorPrimaryBrush", FontWeights.Normal));
        if (message.Used is { } used)
            lines.Children.Add(new ProgressBar { Maximum = 100, Value = used, Height = 4, Margin = new Thickness(0, 8, 0, 6) });
        lines.Children.Add(Line(message.Detail, 11, "TextFillColorSecondaryBrush", FontWeights.Normal));
        if (message.Action != null)
        {
            var button = new Wpf.Ui.Controls.Button
            {
                Content = message.Action,
                Appearance = Wpf.Ui.Controls.ControlAppearance.Primary,
                Margin = new Thickness(0, 8, 0, 0)
            };
            button.Click += (_, _) => { message.Run?.Invoke(); Leave(); };
            lines.Children.Add(button);
        }
        var content = new DockPanel();
        DockPanel.SetDock(icon, Dock.Left);
        content.Children.Add(icon);
        content.Children.Add(lines);
        frame = new Border
        {
            CornerRadius = new CornerRadius(8),
            BorderThickness = new Thickness(1),
            Padding = new Thickness(14, 12, 14, 10),
            Child = content,
            RenderTransform = shift,
            Opacity = 0
        };
        frame.SetResourceReference(Border.BackgroundProperty, "ApplicationBackgroundBrush");
        frame.SetResourceReference(Border.BorderBrushProperty, "CardStrokeColorDefaultBrush");
        Content = frame;

        SourceInitialized += (_, _) =>
        {
            var handle = new HWND(new WindowInteropHelper(this).Handle);
            int style = PInvoke.GetWindowLong(handle, WINDOW_LONG_PTR_INDEX.GWL_EXSTYLE);
            // WS_EX_NOACTIVATE and WS_EX_TOOLWINDOW: no focus, not in Alt+Tab.
            PInvoke.SetWindowLong(handle, WINDOW_LONG_PTR_INDEX.GWL_EXSTYLE, style | 0x08000000 | 0x80);
        };
        life.Tick += (_, _) => Leave();
        MouseEnter += (_, _) => life.Stop();
        MouseLeave += (_, _) => { if (!leaving) life.Start(); };
        MouseLeftButtonUp += (_, _) => { clicked(); Leave(); };
        Closed += (_, _) => { life.Stop(); open.Remove(this); };
    }

    private static TextBlock Line(string text, double size, string brush, FontWeight weight)
    {
        var block = new TextBlock { Text = text, FontSize = size, FontWeight = weight, TextTrimming = TextTrimming.CharacterEllipsis };
        block.SetResourceReference(TextBlock.ForegroundProperty, brush);
        return block;
    }

    public static void Show(ToastMessage message, string? target, int place, int seconds, Action clicked)
    {
        var screens = target == "*" ? Forms.Screen.AllScreens
            : new[] { Forms.Screen.AllScreens.FirstOrDefault(s => s.DeviceName == target) ?? Forms.Screen.PrimaryScreen! };
        foreach (var screen in screens)
        {
            var toast = new Toast(message, screen, place, seconds, clicked);
            open.Add(toast);
            toast.Enter();
        }
    }

    private void Enter()
    {
        var area = screen.WorkingArea;
        var handle = new HWND(new WindowInteropHelper(this).EnsureHandle());
        const SET_WINDOW_POS_FLAGS flags = SET_WINDOW_POS_FLAGS.SWP_NOZORDER | SET_WINDOW_POS_FLAGS.SWP_NOACTIVATE;
        // Move to the screen first, so the size below follows that screen's scale.
        PInvoke.SetWindowPos(handle, default, area.Left, area.Top, 0, 0, flags | SET_WINDOW_POS_FLAGS.SWP_NOSIZE);
        Show();
        if (PInvoke.GetWindowRect(handle, out var rect))
        {
            int width = rect.right - rect.left, height = rect.bottom - rect.top;
            int x = place % 3 == 0 ? area.Left + 12 : place % 3 == 1 ? area.Left + (area.Width - width) / 2 : area.Right - width - 12;
            int step = 12 + slot * ((int)(height / Height * 140) + 8);
            int y = place < 3 ? area.Top + step : area.Bottom - step - height;
            PInvoke.SetWindowPos(handle, default, x, y, 0, 0, flags | SET_WINDOW_POS_FLAGS.SWP_NOSIZE);
        }
        Animate(true, null);
        life.Start();
    }

    private void Leave()
    {
        if (leaving) return;
        leaving = true;
        life.Stop();
        Animate(false, Close);
    }

    private void Animate(bool entering, Action? done)
    {
        var property = place % 3 == 1 ? TranslateTransform.YProperty : TranslateTransform.XProperty;
        double away = place % 3 == 1 ? (place < 3 ? -60 : 60) : place % 3 == 0 ? -340 : 340;
        var time = TimeSpan.FromMilliseconds(320);
        var slide = new DoubleAnimation(entering ? away : 0, entering ? 0 : away, time)
        {
            EasingFunction = new CubicEase { EasingMode = entering ? EasingMode.EaseOut : EasingMode.EaseIn }
        };
        if (done != null) slide.Completed += (_, _) => done();
        frame.BeginAnimation(OpacityProperty, new DoubleAnimation(entering ? 1 : 0, time));
        shift.BeginAnimation(property, slide);
    }

    [DllImport("shell32.dll")]
    private static extern int SHQueryUserNotificationState(out int state);

    public static bool UserIsBusy => SHQueryUserNotificationState(out int state) == 0 && state is >= 1 and <= 4;

    private static System.Media.SoundPlayer? player;

    public static void CloseAll()
    {
        foreach (var toast in open.ToArray()) toast.Close();
        player?.Stop();
        player?.Dispose();
        player = null;
    }

    public static void Chime(int volume)
    {
        const int rate = 44100, count = rate * 7 / 10;
        var stream = new MemoryStream();
        var writer = new BinaryWriter(stream);
        writer.Write("RIFF"u8); writer.Write(36 + count * 2); writer.Write("WAVEfmt "u8);
        writer.Write(16); writer.Write((short)1); writer.Write((short)1); writer.Write(rate); writer.Write(rate * 2);
        writer.Write((short)2); writer.Write((short)16); writer.Write("data"u8); writer.Write(count * 2);
        for (int i = 0; i < count; i++)
        {
            double t = (double)i / rate, sum = 0;
            foreach (var (start, pitch) in new[] { (0.0, 659.25), (0.13, 987.77) })
            {
                double at = t - start;
                if (at < 0) continue;
                double envelope = Math.Min(1, at / .008) * Math.Exp(-at * 7);
                sum += envelope * (Math.Sin(2 * Math.PI * pitch * at) + .2 * Math.Sin(4 * Math.PI * pitch * at));
            }
            sum *= Math.Min(1, (count - i) / (rate * .05));
            writer.Write((short)(sum * volume / 100 * 13000));
        }
        stream.Position = 0;
        player?.Dispose();
        player = new System.Media.SoundPlayer(stream);
        player.Play();
    }
}