using Gdi = System.Drawing;
using Forms = System.Windows.Forms;

namespace AIUsage.Desktop;

// Render with WPF, then present the pixels in an opaque HWND. Explorer can obscure
// per-pixel-alpha child windows even after SetParent and SetWindowPos succeed.
internal sealed class TaskbarSurface : Forms.Form
{
    private readonly Forms.ToolTip tip = new();
    private Gdi.Bitmap? image;
    private TaskbarArtwork? artwork;
    internal bool Painted { get; private set; }

    public TaskbarSurface(Action<TaskbarProviders> open)
    {
        Text = "AI Usage Meter";
        StartPosition = Forms.FormStartPosition.Manual;
        AutoScaleMode = Forms.AutoScaleMode.None;
        FormBorderStyle = Forms.FormBorderStyle.None;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        ResizeRedraw = true;
        Cursor = Forms.Cursors.Hand;
        MouseUp += (_, e) =>
        {
            if (e.Button == Forms.MouseButtons.Left && artwork != null && ClientSize.Width > 0)
                open(artwork.ProviderAt((double)e.X / ClientSize.Width));
        };
    }

    protected override bool ShowWithoutActivation => true;

    protected override Forms.CreateParams CreateParams
    {
        get
        {
            var parameters = base.CreateParams;
            parameters.ExStyle |= 0x08000080; // WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW
            return parameters;
        }
    }

    public void UpdateMeter(TaskbarArtwork next)
    {
        if (artwork == next && image?.Size == ClientSize) return;
        artwork = next;
        tip.SetToolTip(this, next.Readout.Tooltip);
        AccessibleName = next.Readout.Tooltip;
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
        var next = artwork.Rasterize(ClientSize.Width, ClientSize.Height);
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
        foreach (var providers in Enum.GetValues<TaskbarProviders>())
        foreach (var light in new[] { false, true })
        {
            var readout = TaskbarReadout.Create(providers, new(new(42.6, null)), new(new(64, null), new(32, null)), light);
            var art = new TaskbarArtwork(readout, light);
            sample.ClientSize = new Gdi.Size(art.Width, TaskbarArtwork.Height);
            sample.UpdateMeter(art);
            using var pixels = new Gdi.Bitmap(art.Width, TaskbarArtwork.Height);
            sample.DrawToBitmap(pixels, new Gdi.Rectangle(0, 0, pixels.Width, pixels.Height));
            if (!sample.Painted) throw new InvalidOperationException("Taskbar meter did not paint");
            art.VerifyPixels(pixels);
            var left = providers == TaskbarProviders.Codex ? TaskbarProviders.Codex : TaskbarProviders.Cursor;
            var right = providers == TaskbarProviders.Cursor ? TaskbarProviders.Cursor : TaskbarProviders.Codex;
            if (art.ProviderAt(.1) != left || art.ProviderAt(.9) != right)
                throw new InvalidOperationException("Incorrect provider hit targets");
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            image?.Dispose();
            image = null;
            tip.Dispose();
        }
        base.Dispose(disposing);
    }
}
