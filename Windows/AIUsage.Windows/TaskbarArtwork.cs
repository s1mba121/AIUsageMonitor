using System.Globalization;
using System.Windows.Media.Imaging;
using Gdi = System.Drawing;

namespace AIUsage.Desktop;

internal sealed class TaskbarArtwork
{
    private const int Padding = 6;
    private const int Gap = 15;
    private const int IconSize = 17;
    private const int LabelOffset = IconSize + 5;
    public const int Height = 26;

    private readonly DrawingGroup drawing = new();
    private readonly int codexStart;
    public int Width { get; }
    public TaskbarReadout Readout { get; }
    public bool Light { get; }

    public TaskbarArtwork(TaskbarReadout readout, bool light)
    {
        Readout = readout;
        Light = light;
        var ink = new SolidColorBrush(light ? Color.FromRgb(25, 27, 31) : Color.FromRgb(245, 246, 248));
        var face = new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal);
        using var context = drawing.Open();

        int DrawProvider(string key, string value, int x)
        {
            var icon = (Geometry)Application.Current.FindResource(key);
            var box = icon.Bounds;
            double scale = IconSize / Math.Max(box.Width, box.Height);
            double dx = x + (IconSize - box.Width * scale) / 2 - box.Left * scale;
            double dy = (Height - box.Height * scale) / 2 - box.Top * scale;
            context.PushTransform(new MatrixTransform(scale, 0, 0, scale, dx, dy));
            context.DrawGeometry(ink, null, icon);
            context.Pop();

            var label = new FormattedText(value, CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
                face, 14, ink, 1.0);
            context.DrawText(label, new Point(x + LabelOffset, (Height - label.Height) / 2));
            return x + LabelOffset + (int)Math.Ceiling(label.Width);
        }

        int right = Padding;
        if (readout.CursorText is string cursor) right = DrawProvider("CursorIcon", cursor, right);
        if (readout.CodexText is string codex)
        {
            codexStart = right + (readout.CursorText == null ? 0 : Gap);
            right = DrawProvider("CodexIcon", codex, codexStart);
        }
        Width = right + Padding;
    }

    public TaskbarProviders ProviderAt(double fraction) =>
        Readout.CodexText != null && (Readout.CursorText == null || fraction * Width >= codexStart - Gap / 2d)
            ? TaskbarProviders.Codex : TaskbarProviders.Cursor;

    public Gdi.Bitmap Rasterize(int width, int height)
    {
        var visual = new DrawingVisual();
        using (var context = visual.RenderOpen())
        {
            var background = new SolidColorBrush(Light ? Color.FromRgb(237, 241, 247) : Color.FromRgb(34, 35, 38));
            context.DrawRectangle(background, null, new Rect(0, 0, width, height));
            context.PushTransform(new ScaleTransform((double)width / Width, (double)height / Height));
            context.DrawDrawing(drawing);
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

    internal void VerifyPixels(Gdi.Bitmap pixels)
    {
        void RequireInk(int left, int end)
        {
            int background = pixels.GetPixel(0, 0).ToArgb();
            int count = 0;
            for (int x = left; x < end; x++)
                for (int y = 0; y < Height; y++)
                    if (pixels.GetPixel(x, y).ToArgb() != background) count++;
            if (count < 12) throw new InvalidOperationException("Missing taskbar icon or label");
        }

        if (Readout.CursorText != null)
        {
            RequireInk(Padding, Padding + IconSize);
            RequireInk(Padding + LabelOffset, codexStart > 0 ? codexStart - Gap : Width - Padding);
        }
        if (Readout.CodexText != null)
        {
            RequireInk(codexStart, codexStart + IconSize);
            RequireInk(codexStart + LabelOffset, Width - Padding);
        }
    }
}
