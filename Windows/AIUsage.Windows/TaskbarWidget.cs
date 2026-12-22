using System.Collections.Generic;
using System.Windows.Automation;
using System.Windows.Interop;
using Windows.Win32;
using Windows.Win32.Foundation;
using Windows.Win32.UI.WindowsAndMessaging;

namespace AIUsage.Desktop;

internal sealed class TaskbarWidget(Window owner, Action open) : IDisposable
{
    private HwndSource? source;
    private readonly Meter meter = new();
    private bool checking;
    private int generation;

    public void Render(Limits cursor, Limits codex, string summary) => meter.Render(cursor, codex, summary);

    private static List<SpanX> Occupied(nint bar, int left, int right)
    {
        var root = AutomationElement.FromHandle(bar);
        var controls = root.FindAll(TreeScope.Descendants, new OrCondition(
            new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Button),
            new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.ListItem),
            new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.MenuItem),
            new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.CheckBox),
            new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.ToolBar)));
        var result = new List<SpanX>();
        foreach (AutomationElement item in controls)
        {
            var bounds = item.Current.BoundingRectangle;
            if (bounds.IsEmpty || bounds.Width <= 0 || bounds.Width >= right - left || item.Current.IsOffscreen) continue;
            result.Add(new((int)Math.Floor(bounds.Left - left), (int)Math.Ceiling(bounds.Right - left)));
        }
        return result;
    }

    public async Task<bool> PositionAsync()
    {
        if (checking) return source is not null;
        checking = true;
        int ticket = generation;
        try
        {
            var bar = PInvoke.FindWindow("Shell_TrayWnd", null);
            if (bar == default(HWND) || !PInvoke.GetWindowRect(bar, out var rect)) return Detach();
            int width = rect.right - rect.left, height = rect.bottom - rect.top;
            double scale = PInvoke.GetDpiForWindow(bar) / 96d;
            if (scale <= 0 || height < meter.Height * scale || height >= width) return Detach();
            var occupied = await Task.Run(() => Occupied((nint)bar, rect.left, rect.right));
            if (ticket != generation) return false;
            if (!PInvoke.IsWindow(bar) || !PInvoke.GetWindowRect(bar, out var current) ||
                current.left != rect.left || current.right != rect.right || current.top != rect.top ||
                current.bottom != rect.bottom) return Detach();
            int w = (int)Math.Ceiling(meter.Width * scale), h = (int)Math.Ceiling(meter.Height * scale);
            // Reserve the notification area even when Explorer exposes only some of its controls.
            if (occupied.Count < 2) return Detach();
            occupied.Add(new(0, (int)(160 * scale)));
            occupied.Add(new(width - (int)(240 * scale), width));
            int? x = TaskbarLayout.Place(width, w, (int)Math.Ceiling(8 * scale), occupied);
            if (x == null) return Detach();
            if (source is null || source.IsDisposed || PInvoke.GetParent(new HWND(source.Handle)) != bar)
            {
                Detach();
                // Reparent only our WS_CHILD window, never a window belonging to Explorer.
                var args = new HwndSourceParameters("AI Usage", w, h)
                {
                    ParentWindow = new WindowInteropHelper(owner).EnsureHandle(),
                    WindowStyle = 0x40000000
                };
                source = new HwndSource(args) { RootVisual = meter };
                meter.MouseLeftButtonUp -= Open;
                meter.MouseLeftButtonUp += Open;
                var child = new HWND(source.Handle);
                PInvoke.SetParent(child, bar);
                if (PInvoke.GetParent(child) != bar) return Detach();
            }
            if (!PInvoke.SetWindowPos(new HWND(source.Handle), default, x.Value, (height - h) / 2, w, h,
                    SET_WINDOW_POS_FLAGS.SWP_NOACTIVATE | SET_WINDOW_POS_FLAGS.SWP_SHOWWINDOW))
                return Detach();
            return true;
        }
        catch (Exception ex) when (ex is System.Runtime.InteropServices.COMException or InvalidOperationException
            or ElementNotAvailableException or ArgumentException or System.ComponentModel.Win32Exception or UnauthorizedAccessException)
        {
            return Detach();
        }
        finally { checking = false; }
    }

    private void Open(object sender, System.Windows.Input.MouseButtonEventArgs e) => open();

    private bool Detach()
    {
        if (source is { IsDisposed: false })
        {
            source.RootVisual = null;
            source.Dispose();
        }
        source = null;
        return false;
    }

    public void Dispose()
    {
        generation++;
        Detach();
    }
}
