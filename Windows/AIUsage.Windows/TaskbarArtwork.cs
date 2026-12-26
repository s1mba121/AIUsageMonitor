using System.Collections.Generic;
using System.Globalization;
using System.Windows.Media.Imaging;

namespace AIUsage.Desktop;

internal sealed class TaskbarArtwork
{
    private const int Padding = 6;
    private const int Gap = 15;
    private const int IconSize = 17;
    private const int LabelOffset = IconSize + 5;
    public const int Height = 32;

    private sealed record Segment(string ProviderId, string Text, int IconStart, int LabelStart, int End);

    private readonly DrawingGroup drawing = new();
    private readonly Segment[] segments;
    public int Width { get; }
    public TaskbarReadout Readout { get; }
    public bool Light { get; }

    public TaskbarArtwork(TaskbarReadout readout, bool light, Func<string, Geometry?> iconFor)
    {
        Readout = readout;
        Light = light;
        var ink = new SolidColorBrush(light ? Color.FromRgb(25, 27, 31) : Color.FromRgb(245, 246, 248));
        var face = new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal);
        using var context = drawing.Open();

        var layout = new List<Segment>();
        int right = Padding;
        foreach (var entry in readout.Entries)
        {
            if (layout.Count > 0) right += Gap;
            int start = right;
            var icon = iconFor(entry.ProviderId);
            if (icon != null)
            {
                var box = icon.Bounds;
                double scale = IconSize / Math.Max(box.Width, box.Height);
                double dx = start + (IconSize - box.Width * scale) / 2 - box.Left * scale;
                double dy = (Height - box.Height * scale) / 2 - box.Top * scale;
                context.PushTransform(new MatrixTransform(scale, 0, 0, scale, dx, dy));
                context.DrawGeometry(ink, null, icon);
                context.Pop();
            }
            else
            {
                var fallback = new RectangleGeometry(new Rect(start + 2, (Height - 13) / 2d, 13, 13), 3, 3);
                context.DrawGeometry(ink, null, fallback);
            }

            int labelStart = start + LabelOffset;
            var label = new FormattedText(entry.Text, CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
                face, 14, ink, 1.0);
            context.DrawText(label, new Point(labelStart, (Height - label.Height) / 2));
            int end = labelStart + (int)Math.Ceiling(label.Width);
            layout.Add(new Segment(entry.ProviderId, entry.Text, start, labelStart, end));
            right = end;
        }
        segments = layout.ToArray();
        Width = right + Padding;
    }

    public string? ProviderAt(double fraction)
    {
        if (segments.Length == 0) return null;
        double position = Math.Clamp(fraction, 0, 1) * Width;
        for (int index = 0; index < segments.Length; index++)
            if (index == segments.Length - 1 || position < segments[index].End + Gap / 2d)
                return segments[index].ProviderId;
        return segments[^1].ProviderId;
    }

    public BitmapSource Rasterize(int width, int height, float glow = 0, bool pressed = false)
    {
        var visual = new DrawingVisual();
        using (var context = visual.RenderOpen())
        {
            // Zero-alpha pixels pass mouse events through a layered window, even between digits.
            var background = new SolidColorBrush(Color.FromArgb(1, 0, 0, 0));
            context.DrawRectangle(background, null, new Rect(0, 0, width, height));
            if (glow > 0)
            {
                // The soft rounded plate of Windows 11 taskbar buttons, weaker while pressed.
                double unit = (double)height / Height;
                double ease = glow * glow * (3 - 2 * glow);
                byte fill = (byte)(ease * (Light ? pressed ? 90 : 165 : pressed ? 10 : 20));
                context.DrawRoundedRectangle(new SolidColorBrush(Color.FromArgb(fill, 255, 255, 255)),
                    new Pen(new SolidColorBrush(Color.FromArgb((byte)(ease * (Light ? 18 : 16)),
                        Light ? (byte)0 : (byte)255, Light ? (byte)0 : (byte)255, Light ? (byte)0 : (byte)255)), unit),
                    new Rect(unit / 2, unit / 2, Math.Max(0, width - unit), Math.Max(0, height - unit)),
                    4 * unit, 4 * unit);
            }
            context.PushTransform(new ScaleTransform((double)width / Width, (double)height / Height));
            context.DrawDrawing(drawing);
            context.Pop();
        }
        var rendered = new RenderTargetBitmap(width, height, 96, 96, PixelFormats.Pbgra32);
        rendered.Render(visual);
        return rendered;
    }

    internal void VerifyPixels(BitmapSource pixels)
    {
        var colors = new uint[pixels.PixelWidth * pixels.PixelHeight];
        pixels.CopyPixels(colors, pixels.PixelWidth * 4, 0);
        void RequireInk(int left, int end)
        {
            if (end <= left) return;
            int count = 0;
            for (int x = left; x < Math.Min(end, pixels.PixelWidth); x++)
                for (int y = 0; y < pixels.PixelHeight; y++)
                    if ((colors[y * pixels.PixelWidth + x] >> 24) > 128) count++;
            if (count < 12) throw new InvalidOperationException("Missing taskbar icon or label");
        }

        foreach (var segment in segments)
        {
            RequireInk(segment.IconStart, segment.IconStart + IconSize);
            if (!string.IsNullOrWhiteSpace(segment.Text)) RequireInk(segment.LabelStart, segment.End);
        }
    }
}