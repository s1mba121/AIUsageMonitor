using Gdi = System.Drawing;
using Forms = System.Windows.Forms;

namespace AIUsage.Desktop;

internal sealed class TaskbarSurface : Forms.Form
{
    private readonly Forms.ToolTip tip = new();
    private Gdi.Bitmap? image;
    private TaskbarArtwork? artwork;
    private bool hover, pressed;
    private float glow; // 0 = no hover plate, 1 = fully shown
    private readonly Forms.Timer fade = new() { Interval = 15 };
    internal bool Painted { get; private set; }

    public TaskbarSurface(Action<string> open)
    {
        Text = "AI Usage Meter";
        StartPosition = Forms.FormStartPosition.Manual;
        AutoScaleMode = Forms.AutoScaleMode.None;
        FormBorderStyle = Forms.FormBorderStyle.None;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        ResizeRedraw = true;
        Cursor = Forms.Cursors.Hand;
        fade.Tick += (_, _) =>
        {
            float target = hover ? 1 : 0;
            // About 200 ms in either direction.
            glow = target > glow ? Math.Min(target, glow + .08f) : Math.Max(target, glow - .08f);
            if (glow == target) fade.Stop();
            Rebuild();
            Update();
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

    public void UpdateMeter(TaskbarArtwork next)
    {
        if (artwork == next && image?.Size == ClientSize) return;
        artwork = next;
        tip.SetToolTip(this, next.Readout.Tooltip);
        AccessibleName = next.Readout.Tooltip;
        Rebuild();
    }

    private void SetState(bool over, bool down)
    {
        if (hover == over && pressed == down) return;
        hover = over;
        pressed = down;
        fade.Start();
        Rebuild();
    }

    protected override void OnClientSizeChanged(EventArgs e)
    {
        base.OnClientSizeChanged(e);
        Rebuild();
    }

    private void Rebuild()
    {
        if (artwork == null || ClientSize.Width <= 0 || ClientSize.Height <= 0) return;
        var next = artwork.Rasterize(ClientSize.Width, ClientSize.Height, glow, pressed);
        image?.Dispose();
        image = next;
        Painted = false;
        Invalidate();
    }

    protected override void OnPaint(Forms.PaintEventArgs e)
    {
        base.OnPaint(e);
        if (image == null) return;
        e.Graphics.DrawImageUnscaled(image, 0, 0);
        Painted = true;
    }

    internal static void VerifyDemo()
    {
        using var sample = new TaskbarSurface(_ => { });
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
                sample.UpdateMeter(art);
                using var pixels = new Gdi.Bitmap(art.Width, TaskbarArtwork.Height);
                sample.DrawToBitmap(pixels, new Gdi.Rectangle(0, 0, pixels.Width, pixels.Height));
                if (!sample.Painted) throw new InvalidOperationException("Taskbar meter did not paint");
                art.VerifyPixels(pixels);
                if (art.ProviderAt(.05) != entries[0].ProviderId || art.ProviderAt(.95) != entries[^1].ProviderId)
                    throw new InvalidOperationException("Incorrect provider hit targets");
            }
        }
    }

    private static void VerifyBackground(TaskbarArtwork art)
    {
        foreach (double scale in new[] { 1.0, 1.25, 1.5, 2.0 })
        {
            int w = (int)Math.Ceiling(art.Width * scale), h = (int)(TaskbarArtwork.Height * scale);
            int x = (int)(3 * scale), y = h / 2;
            using var idle = art.Rasterize(w, h);
            using var hover = art.Rasterize(w, h, 1);
            using var down = art.Rasterize(w, h, 1, true);
            // Empty space should let the taskbar show through while still accepting mouse input.
            if (idle.GetPixel(0, 0).A != 1 || idle.GetPixel(x, y).A != 1)
                throw new InvalidOperationException("Taskbar meter has an opaque or click-through background");
            if (hover.GetPixel(x, y).A <= down.GetPixel(x, y).A || down.GetPixel(x, y).A <= 1)
                throw new InvalidOperationException("Missing taskbar hover or pressed highlight");
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            image?.Dispose();
            image = null;
            tip.Dispose();
            fade.Dispose();
        }
        base.Dispose(disposing);
    }
}