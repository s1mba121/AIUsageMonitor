using System.Collections.Generic;
using System.Windows.Automation;
using Windows.Win32;
using Windows.Win32.Foundation;
using Windows.Win32.UI.WindowsAndMessaging;
using Screen = System.Windows.Forms.Screen;

namespace AIUsage.Desktop;

internal sealed class TaskbarWidget(Action open) : IDisposable
{
    private TaskbarSurface? panel;
    private readonly TaskbarFallback fallback = new();
    private HWND lastBar;
    private bool requestedNative;
    private Limits cursor = new(null), codex = new(null);
    private string summary = "";
    private bool light;
    private sealed record Layout(Rect Frame, List<SpanX> Buttons);
    private Task<Layout>? probe;
    private (nint Handle, int Left, int Right) probeKey;
    private Layout layout = new(Rect.Empty, []);
    private DateTime nextProbe;
    private const int Width = 44;
    private const int Height = 26;

    public void Render(Limits cursor, Limits codex, string summary)
    {
        this.cursor = cursor;
        this.codex = codex;
        this.summary = summary;
        light = Microsoft.Win32.Registry.GetValue(
            @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
            "SystemUsesLightTheme", 1) is 1;
        if (panel is { IsDisposed: false }) panel.UpdateMeter(cursor, codex, summary, light);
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
        if (lastBar != bar || requestedNative != native)
        {
            requestedNative = native;
            lastBar = bar;
            fallback.Reset();
            Release();
        }
        native = requestedNative && !fallback.Active;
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
            string mode = native ? T("Explorer", "Проводник")
                : fallback.Active ? T("Auto overlay", "Авто · поверх панели") : T("Overlay", "Поверх панели");
            var issue = PlaceWindow(bar, native, rect.left + x.Value, y.Value, w, h, ru, out var actual);
            fallback.Observe(issue == null, native);
            Detail = $"{mode} · {actual} · {issue ?? T("drawn", "отрисовано")}";
            return issue == null;
        }
        catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or InvalidOperationException
            or System.Runtime.InteropServices.COMException or ArgumentException)
        {
            fallback.Observe(false, native);
            Release();
            Detail = $"{ex.GetType().Name} · 0x{ex.HResult:X8}";
            return false;
        }
    }

    private static void ConfigureHandle(HWND hwnd)
    {
        const int noActivate = 0x08000000;
        const int child = 0x40000000;
        const int popup = int.MinValue;
        const WINDOW_LONG_PTR_INDEX extended = WINDOW_LONG_PTR_INDEX.GWL_EXSTYLE;
        const WINDOW_LONG_PTR_INDEX standard = WINDOW_LONG_PTR_INDEX.GWL_STYLE;

        int ex = PInvoke.GetWindowLong(hwnd, extended);
        if ((ex & noActivate) == 0) PInvoke.SetWindowLong(hwnd, extended, ex | noActivate);
        int original = PInvoke.GetWindowLong(hwnd, standard);
        int desired = (original & ~popup) | child;
        if (desired != original) PInvoke.SetWindowLong(hwnd, standard, desired);
    }

    private string? PlaceWindow(HWND bar, bool native, int x, int y, int w, int h, bool ru, out string actual)
    {
        actual = "—";
        if (panel is { IsDisposed: true } || (panel != null && embedded != native)) Release();
        embedded = native;
        if (panel == null)
        {
            panel = new TaskbarSurface(open)
            {
                Bounds = new System.Drawing.Rectangle(x, y, w, h),
                TopMost = !native
            };
            panel.UpdateMeter(cursor, codex, summary, light);
        }
        bool first = !panel.Visible;
        if (first) panel.Show();
        var hwnd = new HWND(panel.Handle);
        if (!PInvoke.IsWindow(hwnd)) return "HWND";

        var point = new System.Drawing.Point(x, y);
        if (native)
        {
            if (!PInvoke.ScreenToClient(bar, ref point)) return Error("ScreenToClient");
            if (PInvoke.GetParent(hwnd) != bar)
            {
                ConfigureHandle(hwnd);
                PInvoke.SetParent(hwnd, bar);
                var error = Error("SetParent");
                if (PInvoke.GetParent(hwnd) != bar) return error;
                first = true;
            }
        }

        // Explorer's XAML bridge spans the taskbar. Our child must stay above it.
        HWND order = native ? default : new HWND((nint)(-1));
        var flags = SET_WINDOW_POS_FLAGS.SWP_NOACTIVATE | SET_WINDOW_POS_FLAGS.SWP_SHOWWINDOW;
        if (first) flags |= SET_WINDOW_POS_FLAGS.SWP_FRAMECHANGED;
        if (!PInvoke.SetWindowPos(hwnd, order, point.X, point.Y, w, h, flags)) return Error("SetWindowPos");
        if (first || !panel.Painted) panel.Refresh();
        if (!PInvoke.GetWindowRect(hwnd, out var bounds)) return Error("GetWindowRect");
        int width = bounds.right - bounds.left, height = bounds.bottom - bounds.top;
        actual = $"X {bounds.left}, Y {bounds.top} · {width}×{height}";
        if (native && PInvoke.GetParent(hwnd) != bar) return "GetParent";
        if (!PInvoke.IsWindowVisible(hwnd)) return ru ? "скрыто" : "hidden";
        if (Math.Abs(bounds.left - x) > 1 || Math.Abs(bounds.top - y) > 1 || width != w || height != h)
            return ru ? "смещение окна" : "bounds changed";
        if (!panel.Painted) return ru ? "нет отрисовки" : "no paint";
        var center = new System.Drawing.Point(bounds.left + width / 2, bounds.top + height / 2);
        if (PInvoke.WindowFromPoint(center) != hwnd)
            return ru ? "окно перекрыто" : "window covered";
        return null;
    }

    private static string Error(string operation) =>
        $"{operation} · Win32 {System.Runtime.InteropServices.Marshal.GetLastPInvokeError()}";

    private void Release()
    {
        panel?.Dispose();
        panel = null;
    }

    public bool Hide(string detail = "")
    {
        Detail = detail;
        if (detail == "") fallback.Reset();
        if (panel is { IsDisposed: false, Visible: true }) panel.Hide();
        return false;
    }

    public void Dispose() => Release();
}
