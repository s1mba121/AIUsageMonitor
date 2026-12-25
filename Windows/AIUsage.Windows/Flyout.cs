using System.Collections.Generic;
using System.Windows.Input;
using System.Windows.Interop;
using Windows.Win32;
using Windows.Win32.Foundation;
using Windows.Win32.UI.WindowsAndMessaging;
using Forms = System.Windows.Forms;

namespace AIUsage.Desktop;

internal sealed record FlyoutRow(string Name, string Value, double? Used, string Reset);

// Small panel above the taskbar meter, in the manner of a Windows 11 flyout.
internal sealed class Flyout : Window
{
    // The limits panel.
    public Flyout(IEnumerable<FlyoutRow> rows, string openText, Action open) : this(320)
    {
        var list = new StackPanel { Margin = new Thickness(16) };
        foreach (var row in rows)
        {
            var head = new DockPanel();
            var value = Text(row.Value, 14, "TextFillColorPrimaryBrush");
            value.FontWeight = FontWeights.SemiBold;
            DockPanel.SetDock(value, Dock.Right);
            head.Children.Add(value);
            head.Children.Add(Text(row.Name, 13, "TextFillColorPrimaryBrush"));
            list.Children.Add(head);
            list.Children.Add(new ProgressBar { Maximum = 100, Value = row.Used ?? 0, Height = 4, Margin = new Thickness(0, 6, 0, 4) });
            var reset = Text(row.Reset, 11, "TextFillColorSecondaryBrush");
            reset.Margin = new Thickness(0, 0, 0, 12);
            list.Children.Add(reset);
        }
        var button = new Wpf.Ui.Controls.Button { Content = openText, HorizontalAlignment = System.Windows.HorizontalAlignment.Stretch };
        button.Click += (_, _) => { Close(); open(); };
        list.Children.Add(button);
        Present(list);
    }

    // The tray menu. An entry without an action is a separator.
    public Flyout(IEnumerable<(string Text, Action? Run)> items) : this(240)
    {
        var list = new StackPanel { Margin = new Thickness(4) };
        foreach (var item in items)
        {
            if (item.Run is not { } run)
            {
                var line = new Border { Height = 1, Margin = new Thickness(8, 4, 8, 4) };
                line.SetResourceReference(Border.BackgroundProperty, "CardStrokeColorDefaultBrush");
                list.Children.Add(line);
                continue;
            }
            var choice = new Wpf.Ui.Controls.Button
            {
                Content = item.Text,
                Appearance = Wpf.Ui.Controls.ControlAppearance.Transparent,
                BorderThickness = new Thickness(0),
                Padding = new Thickness(12, 8, 12, 8),
                HorizontalAlignment = System.Windows.HorizontalAlignment.Stretch,
                HorizontalContentAlignment = System.Windows.HorizontalAlignment.Left
            };
            choice.Click += (_, _) => { Close(); run(); };
            list.Children.Add(choice);
        }
        Present(list);
    }

    private Flyout(double width)
    {
        Title = "AI Usage";
        Width = width;
        SizeToContent = SizeToContent.Height;
    }

    private void Present(StackPanel list)
    {
        WindowStyle = WindowStyle.None;
        ResizeMode = ResizeMode.NoResize;
        AllowsTransparency = true;
        Background = System.Windows.Media.Brushes.Transparent;
        ShowInTaskbar = false;
        Topmost = true;

        var frame = new Border { CornerRadius = new CornerRadius(8), BorderThickness = new Thickness(1), Child = list };
        frame.SetResourceReference(Border.BackgroundProperty, "ApplicationBackgroundBrush");
        frame.SetResourceReference(Border.BorderBrushProperty, "CardStrokeColorDefaultBrush");
        Content = frame;

        // Rises a little and fades in, like the Windows 11 flyouts.
        var shift = new TranslateTransform(0, 16);
        frame.RenderTransform = shift;
        frame.Opacity = 0;
        var time = TimeSpan.FromMilliseconds(200);
        var ease = new System.Windows.Media.Animation.CubicEase { EasingMode = System.Windows.Media.Animation.EasingMode.EaseOut };
        ContentRendered += (_, _) =>
        {
            frame.BeginAnimation(OpacityProperty, new System.Windows.Media.Animation.DoubleAnimation(1, time));
            shift.BeginAnimation(TranslateTransform.YProperty,
                new System.Windows.Media.Animation.DoubleAnimation(0, time) { EasingFunction = ease });
        };

        PreviewKeyDown += (_, e) => { if (e.Key == Key.Escape) Close(); };
    }

    private static TextBlock Text(string text, double size, string brush)
    {
        var block = new TextBlock { Text = text, FontSize = size, TextWrapping = TextWrapping.Wrap };
        block.SetResourceReference(TextBlock.ForegroundProperty, brush);
        return block;
    }

    // Opens centred above the pointer, kept inside the work area. Coordinates are physical pixels.
    public void ShowAtPointer()
    {
        var pointer = Forms.Cursor.Position;
        var area = Forms.Screen.FromPoint(pointer).WorkingArea;
        Show();
        UpdateLayout();
        var handle = new HWND(new WindowInteropHelper(this).Handle);
        // Twice: moving to a monitor with another scale changes the window size.
        for (int pass = 0; pass < 2; pass++)
        {
            if (!PInvoke.GetWindowRect(handle, out var rect)) break;
            int width = rect.right - rect.left, height = rect.bottom - rect.top;
            int x = Math.Max(area.Left + 8, Math.Min(pointer.X - width / 2, area.Right - width - 8));
            int y = pointer.Y > area.Top + area.Height / 2 ? area.Bottom - height - 8 : area.Top + 8;
            PInvoke.SetWindowPos(handle, default, x, y, 0, 0,
                SET_WINDOW_POS_FLAGS.SWP_NOSIZE | SET_WINDOW_POS_FLAGS.SWP_NOZORDER);
        }
        PInvoke.SetForegroundWindow(handle);
        Activate();
        Deactivated += (_, _) => Dispatcher.InvokeAsync(Close);
    }
}