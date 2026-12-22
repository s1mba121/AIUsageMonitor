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
    private sealed record Layout(Rect Frame, List<SpanX> Buttons);
    private Task<Layout>? probe;
    private (nint Handle, int Left, int Right) probeKey;
    private Layout layout = new(Rect.Empty, []);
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

    private static Layout MeasureBar(nint bar, int left, int right)
    {
        var result = new List<SpanX>();
        var frame = Rect.Empty;
        try
        {
            var root = AutomationElement.FromHandle(bar);
            var frameElement = root.FindFirst(TreeScope.Descendants,
                new PropertyCondition(AutomationElement.AutomationIdProperty, "TaskbarFrame"));
            if (frameElement != null) frame = frameElement.Current.BoundingRectangle;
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
        return new(frame, result);
    }

    // UI Automation can block while Explorer rebuilds the taskbar. Never block the UI thread on it.
    private void Probe(nint handle, int left, int right)
    {
        var key = (handle, left, right);
        if (probe is { IsCompleted: true })
        {
            if (probeKey == key && probe.IsCompletedSuccessfully) layout = probe.Result;
            probe = null;
        }
        if (probeKey != key) layout = new(Rect.Empty, []);
        if (probe != null || (probeKey == key && DateTime.UtcNow < nextProbe)) return;
        probeKey = key;
        nextProbe = DateTime.UtcNow.AddSeconds(3);
        probe = Task.Run(() => MeasureBar(handle, left, right));
    }

    private bool embedded;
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
        Probe((nint)bar, rect.left, rect.right);
        var frame = layout.Frame;
        bool measured = !frame.IsEmpty && frame.Height >= h && frame.Top >= rect.top && frame.Bottom <= rect.bottom;
        int top = measured ? (int)Math.Round(frame.Top) : rect.top;
        int bottom = measured ? (int)Math.Round(frame.Bottom) : rect.bottom;
        var y = TaskbarLayout.VerticalPosition(top, bottom, screen.Top, screen.Bottom, h);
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
        var x = TaskbarLayout.Place(width, w, (int)Math.Ceiling(5 * scale), layout.Buttons, percent, right);
        if (x == null) return Hide(T("Choose a position manually", "Выберите положение вручную") + $" · {info}");

        try
        {
            if (surface.Children.Count == 0)
            {
                surface.Children.Add(graph);
                surface.MouseLeftButtonUp += Open;
            }
            var failure = PlaceWindow(bar, native, rect.left + x.Value, y.Value, w, h, scale);
            if (failure != null) return Hide($"{failure} · {info}");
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

    private static void ConfigureHandle(HWND hwnd, bool native)
    {
        const int noActivate = 0x08000000;
        const int child = 0x40000000;
        const int popup = int.MinValue;
        const WINDOW_LONG_PTR_INDEX extended = WINDOW_LONG_PTR_INDEX.GWL_EXSTYLE;
        const WINDOW_LONG_PTR_INDEX standard = WINDOW_LONG_PTR_INDEX.GWL_STYLE;

        int ex = PInvoke.GetWindowLong(hwnd, extended);
        if ((ex & noActivate) == 0) PInvoke.SetWindowLong(hwnd, extended, ex | noActivate);
        if (!native) return;
        int original = PInvoke.GetWindowLong(hwnd, standard);
        int desired = (original & ~popup) | child;
        if (desired != original) PInvoke.SetWindowLong(hwnd, standard, desired);
    }

    private Window CreatePanel(bool native, double left, double top)
    {
        var window = new Window
        {
            Title = "AI Usage Meter", Content = surface, Width = Width, Height = Height,
            WindowStyle = WindowStyle.None, ShowInTaskbar = false, ResizeMode = ResizeMode.NoResize,
            ShowActivated = false, Focusable = false, Topmost = !native, AllowsTransparency = true,
            Background = Brushes.Transparent, Left = left, Top = top
        };
        window.SourceInitialized += (_, _) =>
        {
            ConfigureHandle(new HWND(new WindowInteropHelper(window).Handle), native);
            if (PresentationSource.FromVisual(window) is HwndSource source)
                source.CompositionTarget.RenderMode = RenderMode.SoftwareOnly;
        };
        window.Closed += (_, _) =>
        {
            window.Content = null;
            if (panel == window) panel = null;
        };
        return window;
    }

    private string? PlaceWindow(HWND bar, bool native, int x, int y, int w, int h, double scale)
    {
        if (panel != null && embedded != native) panel.Close();
        embedded = native;
        panel ??= CreatePanel(native, x / scale, y / scale);
        var helper = new WindowInteropHelper(panel);
        var hwnd = new HWND(helper.EnsureHandle());
        if (!PInvoke.IsWindow(hwnd)) return "HWND";

        var point = new System.Drawing.Point(x, y);
        if (native)
        {
            if (!PInvoke.ScreenToClient(bar, ref point)) return Error("ScreenToClient");
            if (PInvoke.GetParent(hwnd) != bar)
            {
                ConfigureHandle(hwnd, true);
                PInvoke.SetParent(hwnd, bar);
                var error = Error("SetParent");
                if (PInvoke.GetParent(hwnd) != bar) return error;
            }
        }

        if (!panel.IsVisible)
        {
            panel.Show();
            ConfigureHandle(hwnd, native);
            panel.UpdateLayout();
        }
        // Keep the meter above Explorer's XAML surface without covering other taskbar buttons.
        HWND order = native ? default : new HWND((nint)(-1));
        const SET_WINDOW_POS_FLAGS flags = SET_WINDOW_POS_FLAGS.SWP_NOACTIVATE |
            SET_WINDOW_POS_FLAGS.SWP_SHOWWINDOW | SET_WINDOW_POS_FLAGS.SWP_ASYNCWINDOWPOS;
        if (!PInvoke.SetWindowPos(hwnd, order, point.X, point.Y, w, h, flags)) return Error("SetWindowPos");
        if (native && PInvoke.GetParent(hwnd) != bar) return "GetParent";
        return null;
    }

    private static string Error(string operation) =>
        $"{operation} · Win32 {System.Runtime.InteropServices.Marshal.GetLastPInvokeError()}";

    private void Open(object sender, System.Windows.Input.MouseButtonEventArgs e) => open();

    public bool Hide(string detail = "")
    {
        Detail = detail;
        if (panel?.IsVisible == true) panel.Hide();
        return false;
    }

    public void Dispose()
    {
        panel?.Close();
    }
}
