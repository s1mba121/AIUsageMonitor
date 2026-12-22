using System.Collections.Generic;
using System.Windows.Automation;
using System.Windows.Interop;
using Windows.Win32;
using Windows.Win32.Foundation;
using Windows.Win32.UI.WindowsAndMessaging;
using Screen = System.Windows.Forms.Screen;

namespace AIUsage.Desktop;

internal sealed class TaskbarWidget(Action open) : IDisposable
{
    private readonly StackPanel graph = new()
    {
        Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center,
        VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false
    };
    private readonly Grid surface = new() { Background = Brushes.Transparent, Cursor = System.Windows.Input.Cursors.Hand };
    private Window? panel;
    private Task<List<SpanX>>? probe;
    private (nint Handle, int Left, int Right) probeKey;
    private List<SpanX> buttons = [];
    private DateTime nextProbe;
    private const int Width = 44;
    private const int Height = 26;

    public void Render(Limits cursor, Limits codex, string summary)
    {
        surface.ToolTip = summary;
        AutomationProperties.SetName(surface, summary);
        bool light = Microsoft.Win32.Registry.GetValue(
            @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
            "SystemUsesLightTheme", 1) is 1;
        graph.Children.Clear();
        foreach (var limit in new[] { cursor.Primary, codex.Primary, codex.Weekly })
        {
            var fill = limit?.Used >= 100 ? Brushes.OrangeRed : limit?.Used >= 80 ? Brushes.DarkOrange
                : light ? Brushes.Teal : Brushes.PaleTurquoise;
            var track = new Grid { Height = 20, Width = 7, Margin = new Thickness(2, 0, 2, 0) };
            track.Children.Add(new Border { Background = light ? Brushes.Black : Brushes.White,
                Opacity = .30, CornerRadius = new CornerRadius(2) });
            if (limit != null)
                track.Children.Add(new Border { Background = fill, CornerRadius = new CornerRadius(2),
                    VerticalAlignment = VerticalAlignment.Bottom, Height = Math.Clamp(limit.Used / 5, 2, 20) });
            graph.Children.Add(track);
        }
    }

    private static List<SpanX> Occupied(nint bar, int left, int right)
    {
        var result = new List<SpanX>();
        try
        {
            var root = AutomationElement.FromHandle(bar);
            var controls = root.FindAll(TreeScope.Descendants, new OrCondition(
                new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Button),
                new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.ListItem),
                new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.MenuItem),
                new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.CheckBox)));
            foreach (AutomationElement item in controls)
            {
                var bounds = item.Current.BoundingRectangle;
                if (bounds.IsEmpty || bounds.Width <= 0 || bounds.Width >= right - left || item.Current.IsOffscreen) continue;
                result.Add(new((int)Math.Floor(bounds.Left - left), (int)Math.Ceiling(bounds.Right - left)));
            }
        }
        catch (Exception ex) when (ex is System.Runtime.InteropServices.COMException or InvalidOperationException
            or ElementNotAvailableException or ArgumentException or System.ComponentModel.Win32Exception or UnauthorizedAccessException)
        { }
        return result;
    }

    // UI Automation can block while Explorer rebuilds the taskbar. Never block the UI thread on it.
    private void Probe(nint handle, int left, int right)
    {
        var key = (handle, left, right);
        if (probe is { IsCompleted: true })
        {
            if (probeKey == key && probe.IsCompletedSuccessfully) buttons = probe.Result;
            probe = null;
        }
        if (probeKey != key) buttons = [];
        if (probe != null || (probeKey == key && DateTime.UtcNow < nextProbe)) return;
        probeKey = key;
        nextProbe = DateTime.UtcNow.AddSeconds(3);
        probe = Task.Run(() => Occupied(handle, left, right));
    }

    private HwndSource? child;
    public string Detail { get; private set; } = "";

    public bool Position(int? percent, bool native, bool ru)
    {
        string T(string en, string russian) => ru ? russian : en;
        var bar = PInvoke.FindWindow("Shell_TrayWnd", null);
        if (bar == default(HWND) || !PInvoke.IsWindowVisible(bar) || !PInvoke.GetWindowRect(bar, out var rect))
            return Hide(T("Taskbar not found", "Панель задач не найдена"));
        int width = rect.right - rect.left, height = rect.bottom - rect.top;
        double scale = OperatingSystem.IsWindowsVersionAtLeast(10, 0, 14393)
            ? PInvoke.GetDpiForWindow(bar) / 96d : 1;
        if (scale <= 0) scale = 1;
        var screen = Screen.FromHandle((nint)bar).Bounds;
        int w = (int)Math.Ceiling(Width * scale), h = (int)Math.Ceiling(Height * scale);
        var y = TaskbarLayout.VerticalPosition(rect.top, rect.bottom, screen.Top, screen.Bottom, h);
        string info = $"{width}×{height} · {scale:P0}";
        if (height >= width || y == null)
            return Hide(T("Taskbar hidden or too small", "Панель скрыта или слишком мала") + $" · {info} · Y {rect.top}–{rect.bottom}");

        var active = PInvoke.GetForegroundWindow();
        if (!native && active != bar && PInvoke.GetWindowRect(active, out var front) &&
            front.left <= screen.Left && front.top <= screen.Top &&
            front.right >= screen.Right && front.bottom >= screen.Bottom &&
            active != PInvoke.FindWindow("Progman", null) && active != PInvoke.FindWindow("WorkerW", null))
            return Hide(T("Full-screen window detected", "Обнаружено полноэкранное окно"));

        var tray = PInvoke.FindWindowEx(bar, default(HWND), "TrayNotifyWnd", null);
        int right = tray != default(HWND) && PInvoke.GetWindowRect(tray, out var area) && area.left > rect.left + width / 2
            ? Math.Min(width, area.left - rect.left) : width - (int)(250 * scale);
        if (percent == null) Probe((nint)bar, rect.left, rect.right);
        var x = TaskbarLayout.Place(width, w, (int)Math.Ceiling(5 * scale), buttons, percent, right);
        if (x == null) return Hide(T("Choose a position manually", "Выберите положение вручную") + $" · {info}");

        try
        {
            if (surface.Children.Count == 0)
            {
                surface.Children.Add(graph);
                surface.MouseLeftButtonUp += Open;
            }
            bool placed = native
                ? Embed(bar, x.Value, y.Value - rect.top, w, h)
                : Overlay(rect.left + x.Value, y.Value, w, h, scale);
            if (!placed) return Hide(T("Placement failed", "Ошибка размещения") + $" · {info}");
            Detail = (native ? T("Embedded", "Встроен") : T("Overlay", "Поверх панели"))
                + $" · X {rect.left + x.Value}, Y {y.Value} · {info}";
            return true;
        }
        catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or InvalidOperationException
            or System.Runtime.InteropServices.COMException or ArgumentException)
        {
            return Hide($"{ex.GetType().Name} · 0x{ex.HResult:X8}");
        }
    }

    private const SET_WINDOW_POS_FLAGS Show = SET_WINDOW_POS_FLAGS.SWP_NOACTIVATE | SET_WINDOW_POS_FLAGS.SWP_SHOWWINDOW;

    private bool Embed(HWND bar, int x, int y, int w, int h)
    {
        panel?.Close();
        if (child == null || child.IsDisposed || PInvoke.GetParent(new HWND(child.Handle)) != bar)
        {
            ReleaseChild();
            var args = new HwndSourceParameters("AI Usage Meter", w, h)
            {
                ParentWindow = (nint)bar,
                WindowStyle = 0x40000000 // WS_CHILD
            };
            child = new HwndSource(args);
            child.CompositionTarget.BackgroundColor = Color.FromRgb(32, 34, 38);
            child.RootVisual = surface;
        }
        return (bool)PInvoke.SetWindowPos(new HWND(child.Handle), default, x, y, w, h, Show);
    }

    private void ReleaseChild()
    {
        if (child is { IsDisposed: false })
        {
            child.RootVisual = null;
            child.Dispose();
        }
        child = null;
    }

    private bool Overlay(int x, int y, int w, int h, double scale)
    {
        ReleaseChild();
        if (panel == null)
        {
            panel = new Window
            {
                Title = "AI Usage Meter", Content = surface, Width = Width, Height = Height,
                WindowStyle = WindowStyle.None, ShowInTaskbar = false, ResizeMode = ResizeMode.NoResize,
                ShowActivated = false, Focusable = false, Topmost = true, AllowsTransparency = true,
                Background = Brushes.Transparent, Left = x / scale, Top = y / scale
            };
            panel.SourceInitialized += (sender, _) =>
            {
                if (PresentationSource.FromVisual((Window)sender!) is HwndSource source)
                    source.CompositionTarget.RenderMode = RenderMode.SoftwareOnly;
            };
            panel.Closed += (sender, _) => { ((Window)sender!).Content = null; panel = null; };
        }
        if (!panel.IsVisible) panel.Show();
        var handle = new HWND(new WindowInteropHelper(panel).Handle);
        return (bool)PInvoke.SetWindowPos(handle, new HWND((nint)(-1)), x, y, w, h, Show);
    }

    private void Open(object sender, System.Windows.Input.MouseButtonEventArgs e) => open();

    public bool Hide(string detail = "")
    {
        Detail = detail;
        ReleaseChild();
        if (panel?.IsVisible == true) panel.Hide();
        return false;
    }

    public void Dispose()
    {
        ReleaseChild();
        panel?.Close();
    }
}
