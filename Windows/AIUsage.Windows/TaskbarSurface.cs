using System.Windows.Media.Imaging;
using Windows.Win32;
using Windows.Win32.Foundation;
using Windows.Win32.Graphics.Gdi;
using Windows.Win32.UI.WindowsAndMessaging;
using Gdi = System.Drawing;
using Forms = System.Windows.Forms;

namespace AIUsage.Desktop;

internal sealed class TaskbarSurface : Forms.Form
{
    private readonly Forms.ToolTip tip = new();
    private Gdi.Size paintedSize;
    private TaskbarArtwork? artwork;
    private bool hover, pressed;
    private float glow; // 0 = no hover plate, 1 = fully shown
    private readonly Forms.Timer fade = new() { Interval = 15 };

    public TaskbarSurface(Action<string> open)
    {
        Text = "AI Usage Meter";
        StartPosition = Forms.FormStartPosition.Manual;
        AutoScaleMode = Forms.AutoScaleMode.None;
        FormBorderStyle = Forms.FormBorderStyle.None;
        ShowInTaskbar = false;
        // Suppress WinForms background painting. Present supplies the whole layered surface.
        SetStyle(Forms.ControlStyles.Opaque, true);
        Cursor = Forms.Cursors.Hand;
        fade.Tick += (_, _) =>
        {
            float target = hover ? 1 : 0;
            // About 200 ms in either direction.
            glow = target > glow ? Math.Min(target, glow + .08f) : Math.Max(target, glow - .08f);
            if (glow == target) fade.Stop();
            Rebuild();
        };
        MouseEnter += (_, _) => SetState(true, false);
        MouseLeave += (_, _) => SetState(false, false);
        MouseDown += (_, e) => { if (e.Button == Forms.MouseButtons.Left) SetState(true, true); };
        MouseUp += (_, e) =>
        {
            SetState(hover, false);
            if (e.Button != Forms.MouseButtons.Left || artwork == null || ClientSize.Width <= 0) return;
            if (artwork.ProviderAt((double)e.X / ClientSize.Width) is string providerId) open(providerId);
        };
    }

    protected override bool ShowWithoutActivation => true;

    protected override Forms.CreateParams CreateParams
    {
        get
        {
            var parameters = base.CreateParams;
            parameters.ExStyle |= 0x08080080; // WS_EX_NOACTIVATE | WS_EX_LAYERED | WS_EX_TOOLWINDOW
            return parameters;
        }
    }

    protected override void WndProc(ref Forms.Message m)
    {
        // UI Automation requests to a window inside Explorer's taskbar can stall it.
        if (m.Msg == 0x003D) // WM_GETOBJECT
        {
            m.Result = 0;
            return;
        }
        base.WndProc(ref m);
    }

    public bool UpdateMeter(TaskbarArtwork next)
    {
        if (artwork == next && paintedSize == ClientSize) return true;
        artwork = next;
        tip.SetToolTip(this, next.Readout.Tooltip);
        AccessibleName = next.Readout.Tooltip;
        return Rebuild();
    }

    private void SetState(bool over, bool down)
    {
        if (hover == over && pressed == down) return;
        hover = over;
        pressed = down;
        fade.Start();
        Rebuild();
    }

    private bool Rebuild()
    {
        paintedSize = default;
        var size = ClientSize;
        if (artwork == null || !IsHandleCreated || size.Width <= 0 || size.Height <= 0) return false;
        var image = artwork.Rasterize(size.Width, size.Height, glow, pressed);
        if (!Present(new HWND(Handle), image)) return false;
        paintedSize = size;
        return true;
    }

    // WPF already supplies premultiplied BGRA. Copy it straight to a top-down DIB;
    // painting via a WinForms background would flatten the alpha channel.
    private static unsafe bool Present(HWND hwnd, BitmapSource image)
    {
        int width = image.PixelWidth, height = image.PixelHeight;
        var info = new BITMAPINFO
        {
            bmiHeader = new BITMAPINFOHEADER
            {
                biSize = (uint)sizeof(BITMAPINFOHEADER),
                biWidth = width, biHeight = -height, biPlanes = 1, biBitCount = 32
            }
        };
        var dc = PInvoke.CreateCompatibleDC(default);
        if (dc.IsNull) return false;
        HBITMAP bitmap = default;
        try
        {
            void* bits;
            bitmap = PInvoke.CreateDIBSection(dc, &info, DIB_USAGE.DIB_RGB_COLORS, &bits, default, 0);
            if (bitmap.IsNull || bits == null) return false;
            image.CopyPixels(Int32Rect.Empty, (nint)bits, width * height * 4, width * 4);
            if (PInvoke.SelectObject(dc, bitmap).IsNull) return false;
            var blend = new BLENDFUNCTION { SourceConstantAlpha = 255, AlphaFormat = 1 }; // AC_SRC_ALPHA
            return PInvoke.UpdateLayeredWindow(hwnd, default, null, new Gdi.Size(width, height),
                dc, Gdi.Point.Empty, default, blend, UPDATE_LAYERED_WINDOW_FLAGS.ULW_ALPHA);
        }
        finally
        {
            // Deleting this private DC first releases its selection of the bitmap.
            int error = System.Runtime.InteropServices.Marshal.GetLastPInvokeError();
            PInvoke.DeleteDC(dc);
            if (!bitmap.IsNull) PInvoke.DeleteObject(bitmap);
            System.Runtime.InteropServices.Marshal.SetLastPInvokeError(error);
        }
    }

    internal static void VerifyDemo()
    {
        using var host = new Forms.Form();
        using var sample = new TaskbarSurface(_ => { });
        if (!TaskbarWidget.Attach(new HWND(sample.Handle), new HWND(host.Handle)))
            throw new InvalidOperationException("Could not attach the taskbar meter to a test window");
        var cursor = new TaskbarEntry("cursor", "42.6%", "Cursor 42.6%", 42.6);
        var codex = new TaskbarEntry("codex", "64% · 32%", "Codex 5h 64% / week 32%", 64);
        var third = new TaskbarEntry("third", "17%", "Third 17%", 17);
        var cases = new[]
        {
            new[] { cursor },
            new[] { codex },
            new[] { new TaskbarEntry("codex", "44% · 7%", "Codex 5h 44% / week 7%", 44) },
            new[] { cursor, codex },
            new[] { cursor, codex, third }
        };
        Geometry IconFor(string id) => (Geometry)Application.Current.FindResource(id switch
        {
            "cursor" => "CursorIcon",
            "codex" => "CodexIcon",
            _ => "CodexIcon"
        });
        foreach (var entries in cases)
        {
            var readout = TaskbarReadout.Create(entries, true);
            foreach (var light in new[] { false, true })
            {
                var art = new TaskbarArtwork(readout, light, IconFor);
                VerifyBackground(art);
                sample.ClientSize = new Gdi.Size(art.Width, TaskbarArtwork.Height);
                if (!sample.UpdateMeter(art)) throw new InvalidOperationException("Taskbar meter did not paint");
                if (art.ProviderAt(.05) != entries[0].ProviderId || art.ProviderAt(.95) != entries[^1].ProviderId)
                    throw new InvalidOperationException("Incorrect provider hit targets");
            }
        }
    }

    private static void VerifyBackground(TaskbarArtwork art)
    {
        static byte Alpha(BitmapSource image, int x, int y)
        {
            var pixel = new byte[4];
            image.CopyPixels(new Int32Rect(x, y, 1, 1), pixel, 4, 0);
            return pixel[3];
        }

        foreach (double scale in new[] { 1.0, 1.25, 1.5, 2.0 })
        {
            int w = (int)Math.Ceiling(art.Width * scale), h = (int)(TaskbarArtwork.Height * scale);
            int x = (int)(3 * scale), y = h / 2;
            var idle = art.Rasterize(w, h);
            if (scale == 1) art.VerifyPixels(idle);
            if (Alpha(idle, 0, 0) != 1 || Alpha(idle, x, y) != 1)
                throw new InvalidOperationException("Taskbar meter has an opaque or click-through background");
            var hover = Alpha(art.Rasterize(w, h, 1), x, y);
            var down = Alpha(art.Rasterize(w, h, 1, true), x, y);
            if (hover <= down || down <= 1)
                throw new InvalidOperationException("Missing taskbar hover or pressed highlight");
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            tip.Dispose();
            fade.Dispose();
        }
        base.Dispose(disposing);
    }
}