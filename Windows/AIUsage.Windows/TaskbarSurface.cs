using System.Windows.Media.Imaging;
using Gdi = System.Drawing;
using Forms = System.Windows.Forms;

namespace AIUsage.Desktop;

// Render with WPF, then present the pixels in an opaque HWND. Explorer can obscure
// per-pixel-alpha child windows even after SetParent and SetWindowPos succeed.
internal sealed class TaskbarSurface : Forms.Form
{
    private readonly Forms.ToolTip tip = new();
    private Gdi.Bitmap? image;
    private Limits? cursor, codex;
    private string? summary;
    private bool light;
    internal bool Painted { get; private set; }

    public TaskbarSurface(Action open)
    {
        Text = "AI Usage Meter";
        StartPosition = Forms.FormStartPosition.Manual;
        AutoScaleMode = Forms.AutoScaleMode.None;
        FormBorderStyle = Forms.FormBorderStyle.None;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        ResizeRedraw = true;
        Cursor = Forms.Cursors.Hand;
        MouseUp += (_, e) => { if (e.Button == Forms.MouseButtons.Left) open(); };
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

    public void UpdateMeter(Limits a, Limits b, string text, bool lightTheme)
    {
        if (summary != text)
        {
            tip.SetToolTip(this, text);
            AccessibleName = summary = text;
        }
        if (a == cursor && b == codex && light == lightTheme && image?.Size == ClientSize) return;
        (cursor, codex, light) = (a, b, lightTheme);
        Rebuild();
    }

    protected override void OnClientSizeChanged(EventArgs e)
    {
        base.OnClientSizeChanged(e);
        Rebuild();
    }

    private void Rebuild()
    {
        if (cursor == null || codex == null || ClientSize.Width <= 0 || ClientSize.Height <= 0) return;
        var next = Rasterize(cursor, codex, ClientSize.Width, ClientSize.Height, light);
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

    internal static Gdi.Bitmap Rasterize(Limits cursor, Limits codex, int width, int height, bool light)
    {
        var visual = new DrawingVisual();
        using (var context = visual.RenderOpen())
        {
            var background = new SolidColorBrush(light ? Color.FromRgb(237, 241, 247) : Color.FromRgb(34, 35, 38));
            var track = new SolidColorBrush(light ? Color.FromRgb(190, 202, 216) : Color.FromRgb(74, 81, 93));
            context.DrawRectangle(background, null, new Rect(0, 0, width, height));
            context.PushTransform(new ScaleTransform(width / 44d, height / 26d));
            Limit?[] limits = [cursor.Primary, codex.Primary, codex.Weekly];
            for (int i = 0; i < limits.Length; i++)
            {
                double x = 6 + i * 12;
                context.DrawRoundedRectangle(track, null, new Rect(x, 3, 8, 20), 2, 2);
                if (limits[i] is not Limit limit) continue;
                double amount = Math.Clamp(Math.Round(limit.Used / 5), 2, 20);
                var color = limit.Used >= 100 ? Brushes.OrangeRed : limit.Used >= 80 ? Brushes.DarkOrange
                    : light ? Brushes.Teal : Brushes.PaleTurquoise;
                context.DrawRoundedRectangle(color, null, new Rect(x, 23 - amount, 8, amount), 2, 2);
            }
            context.Pop();
        }
        var rendered = new RenderTargetBitmap(width, height, 96, 96, PixelFormats.Pbgra32);
        rendered.Render(visual);
        var format = Gdi.Imaging.PixelFormat.Format32bppPArgb;
        var bitmap = new Gdi.Bitmap(width, height, format);
        var data = bitmap.LockBits(new Gdi.Rectangle(0, 0, width, height), Gdi.Imaging.ImageLockMode.WriteOnly, format);
        try { rendered.CopyPixels(Int32Rect.Empty, data.Scan0, data.Stride * height, data.Stride); }
        finally { bitmap.UnlockBits(data); }
        return bitmap;
    }

    internal static void VerifyDemo()
    {
        using var sample = new TaskbarSurface(() => { }) { ClientSize = new Gdi.Size(44, 26) };
        sample.UpdateMeter(new(new(42.6, null)), new(new(64, null), new(32, null)), "AI Usage", false);
        using var pixels = new Gdi.Bitmap(44, 26);
        sample.DrawToBitmap(pixels, new Gdi.Rectangle(0, 0, 44, 26));
        foreach (int x in new[] { 10, 22, 34 })
        {
            var fill = pixels.GetPixel(x, 20);
            var track = pixels.GetPixel(x, 6);
            if (!sample.Painted || fill.G <= track.G || fill.B <= track.B)
                throw new InvalidOperationException("Taskbar meter did not draw the demo bars.");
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
