using System.Collections.Generic;
using System.Windows.Automation;
using Windows.Win32;
using Windows.Win32.Foundation;
using Windows.Win32.UI.WindowsAndMessaging;
using Screen = System.Windows.Forms.Screen;

namespace AIUsage.Desktop;

internal sealed class TaskbarWidget(Action<string> open, Func<string, Geometry?> iconFor) : IDisposable
{
    private TaskbarSurface? panel;
    private HWND lastBar;
    private TaskbarArtwork? artwork;
    private sealed record Layout(Rect Frame, List<SpanX> Buttons);
    private Task<Layout>? probe;
    private (nint Handle, int Left, int Right) probeKey;
    private Layout layout = new(Rect.Empty, []);
    private DateTime nextProbe;

    public void Render(TaskbarReadout readout)
    {
        bool light = Microsoft.Win32.Registry.GetValue(
            @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
            "SystemUsesLightTheme", 1) is 1;
        if (artwork != null && artwork.Readout.SameAs(readout) && artwork.Light == light) return;
        artwork = new TaskbarArtwork(readout, light, iconFor);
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

    public string Detail { get; private set; } = "";
    public string? ScreenName { get; set; }

    private HWND FindBar()
    {
        var primary = PInvoke.FindWindow("Shell_TrayWnd", null);
        if (ScreenName == null || (primary != default(HWND) && Screen.FromHandle((nint)primary).DeviceName == ScreenName))
            return primary;
        // Other displays have their own taskbar window, if Windows is set to show one.
        for (var bar = PInvoke.FindWindowEx(default(HWND), default(HWND), "Shell_SecondaryTrayWnd", null); bar != default(HWND);
             bar = PInvoke.FindWindowEx(default(HWND), bar, "Shell_SecondaryTrayWnd", null))
            if (Screen.FromHandle((nint)bar).DeviceName == ScreenName) return bar;
        return primary;
    }

    public bool Position(int? percent, bool ru)
    {
        string T(string en, string russian) => ru ? russian : en;
        if (artwork == null) return Hide();
        var bar = FindBar();
        if (bar == default(HWND) || !PInvoke.IsWindowVisible(bar) || !PInvoke.GetWindowRect(bar, out var rect))
            return Hide(T("Taskbar not found", "Панель задач не найдена"));
        if (lastBar != bar)
        {
            lastBar = bar;
            Release();
        }
        int width = rect.right - rect.left, height = rect.bottom - rect.top;
        double scale = OperatingSystem.IsWindowsVersionAtLeast(10, 0, 14393)
            ? PInvoke.GetDpiForWindow(bar) / 96d : 1;
        if (scale <= 0) scale = 1;
        var screen = Screen.FromHandle((nint)bar).Bounds;
        int w = (int)Math.Ceiling(artwork.Width * scale), h = (int)Math.Ceiling(TaskbarArtwork.Height * scale);
        Probe((nint)bar, rect.left, rect.right);
        var frame = layout.Frame;
        bool measured = !frame.IsEmpty && frame.Height >= h && frame.Top >= rect.top && frame.Bottom <= rect.bottom;
        int top = measured ? (int)Math.Round(frame.Top) : rect.top;
        int bottom = measured ? (int)Math.Round(frame.Bottom) : rect.bottom;
        var y = TaskbarLayout.VerticalPosition(top, bottom, screen.Top, screen.Bottom, h);
        string info = $"{width}×{height} · {scale:P0}";
        if (height >= width || y == null)
            return Hide(T("Taskbar hidden or too small", "Панель скрыта или слишком мала") + $" · {info} · Y {rect.top}–{rect.bottom}");

        var tray = PInvoke.FindWindowEx(bar, default(HWND), "TrayNotifyWnd", null);
        int right = tray != default(HWND) && PInvoke.GetWindowRect(tray, out var area) && area.left > rect.left + width / 2
            ? Math.Min(width, area.left - rect.left) : width - (int)(250 * scale);
        var x = TaskbarLayout.Place(width, w, (int)Math.Ceiling(5 * scale), layout.Buttons, percent, right);
        if (x == null) return Hide(T("Choose a position manually", "Выберите положение вручную") + $" · {info}");

        try
        {
            var issue = PlaceWindow(bar, new System.Drawing.Point(rect.left, rect.top), rect.left + x.Value, y.Value, w, h, artwork, ru, out var actual);
            Detail = $"{actual} · {issue ?? T("drawn", "отрисовано")}";
            return issue == null;
        }
        catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or InvalidOperationException
            or System.Runtime.InteropServices.COMException or ArgumentException)
        {
            Release();
            Detail = $"{ex.GetType().Name} · 0x{ex.HResult:X8}";
            return false;
        }
    }

    private string? PlaceWindow(HWND bar, System.Drawing.Point origin, int x, int y, int w, int h, TaskbarArtwork art, bool ru, out string actual)
    {
        actual = "—";
        // Explorer destroys its child windows when it restarts, so a lost handle means a new panel.
        if (panel != null && (panel.IsDisposed || !panel.IsHandleCreated)) Release();
        panel ??= new TaskbarSurface(open) { Size = new System.Drawing.Size(w, h) };
        panel.UpdateMeter(art);
        var hwnd = new HWND(panel.Handle);
        if (!PInvoke.IsWindow(hwnd)) return "HWND";
        if (PInvoke.GetParent(hwnd) != bar && !Attach(hwnd, bar))
        {
            var error = Error("SetParent");
            Release();
            return error;
        }

        // Child coordinates are relative to the taskbar. HWND_TOP keeps us above its XAML layer.
        int left = x - origin.X, above = y - origin.Y;
        var top = default(HWND);
        var flags = SET_WINDOW_POS_FLAGS.SWP_NOACTIVATE | SET_WINDOW_POS_FLAGS.SWP_SHOWWINDOW;
        bool first = !panel.Visible;
        if (first) panel.Show();
        if (!PInvoke.SetWindowPos(hwnd, top, left, above, w, h, flags)) return Error("SetWindowPos");
        if (first || !panel.Painted) panel.Refresh();
        if (!PInvoke.GetWindowRect(hwnd, out var bounds)) return Error("GetWindowRect");
        int width = bounds.right - bounds.left, height = bounds.bottom - bounds.top;
        actual = $"X {bounds.left}, Y {bounds.top} · {width}×{height}";
        if (!PInvoke.IsWindowVisible(hwnd)) return ru ? "скрыто" : "hidden";
        if (Math.Abs(bounds.left - x) > 1 || Math.Abs(bounds.top - y) > 1 || width != w || height != h)
            return ru ? "смещение окна" : "bounds changed";
        if (!panel.Painted) return ru ? "нет отрисовки" : "no paint";
        var center = new System.Drawing.Point(bounds.left + width / 2, bounds.top + height / 2);
        if (PInvoke.WindowFromPoint(center) != hwnd)
            return ru ? "окно перекрыто" : "window covered";
        return null;
    }

    private static bool Attach(HWND hwnd, HWND bar)
    {
        const int Popup = unchecked((int)0x80000000), Child = 0x40000000;
        int style = PInvoke.GetWindowLong(hwnd, WINDOW_LONG_PTR_INDEX.GWL_STYLE);
        PInvoke.SetWindowLong(hwnd, WINDOW_LONG_PTR_INDEX.GWL_STYLE, (style & ~Popup) | Child);
        PInvoke.SetParent(hwnd, bar);
        if (PInvoke.GetParent(hwnd) != bar) return false;
        // The Windows 11 taskbar does not show a plain GDI child; a layered one has its own surface.
        return PInvoke.SetLayeredWindowAttributes(hwnd, default, 255, LAYERED_WINDOW_ATTRIBUTES_FLAGS.LWA_ALPHA);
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
        if (panel is { IsDisposed: false, Visible: true }) panel.Hide();
        return false;
    }

    public void Dispose() => Release();
}