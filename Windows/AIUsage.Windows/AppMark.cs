using System.Windows.Media.Imaging;

namespace AIUsage.Desktop;

public sealed class AppMark : FrameworkElement
{
    protected override void OnDpiChanged(DpiScale oldDpi, DpiScale newDpi)
    {
        base.OnDpiChanged(oldDpi, newDpi);
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext dc)
    {
        base.OnRender(dc);
        double scale = VisualTreeHelper.GetDpi(this).DpiScaleX;
        int side = (int)Math.Round(Math.Min(ActualWidth, ActualHeight) * scale);
        if (side < 16) return;
        Draw(dc, side, scale);
    }

    private static void Draw(DrawingContext dc, int side, double scale)
    {
        // Align the straight edges to device pixels while keeping both curves antialiased.
        int left = (int)Math.Round(side * .215);
        int right = side - left;
        int top = (int)Math.Round(side * .21);
        int thickness = (int)Math.Round(side * .15);
        int middle = (int)Math.Round(side * .53);
        int gap = Math.Max(1, (int)Math.Round(side * .06));
        double radius = (right - left) / 2d;
        double inner = radius - thickness;

        dc.PushTransform(new ScaleTransform(1 / scale, 1 / scale));
        var tile = new LinearGradientBrush(Color.FromRgb(48,48,48), Color.FromRgb(14,14,14), 90);
        dc.DrawRoundedRectangle(tile, new Pen(new SolidColorBrush(Color.FromArgb(48,255,255,255)), 1),
            new Rect(.5, .5, side - 1, side - 1), side * .225, side * .225);
        var mark = new StreamGeometry();
        using (var path = mark.Open())
        {
            path.BeginFigure(new Point(left, top), true, true);
            path.LineTo(new Point(left + thickness, top), false, false);
            path.LineTo(new Point(left + thickness, middle), false, false);
            path.ArcTo(new Point(right - thickness, middle), new Size(inner, inner),
                0, false, SweepDirection.Counterclockwise, false, false);
            path.LineTo(new Point(right - thickness, top + thickness + gap), false, false);
            path.LineTo(new Point(right, top + thickness + gap), false, false);
            path.LineTo(new Point(right, middle), false, false);
            path.ArcTo(new Point(left, middle), new Size(radius, radius),
                0, false, SweepDirection.Clockwise, false, false);
        }
        dc.DrawGeometry(Brushes.White, null, mark);
        dc.DrawRectangle(new SolidColorBrush(Color.FromRgb(255,99,26)), null,
            new Rect(right - thickness, top, thickness, thickness));
        dc.Pop();
    }

    internal static void VerifyEdges()
    {
        foreach (var scale in new[] { 1d, 1.25, 1.5, 1.75, 2, 2.5, 3 })
        {
            int side = (int)(64 * scale);
            var visual = new DrawingVisual();
            using (var context = visual.RenderOpen()) Draw(context, side, scale);
            var image = new RenderTargetBitmap(side, side, 96 * scale, 96 * scale, PixelFormats.Pbgra32);
            image.Render(visual);
            var row = new byte[side * 4];
            image.CopyPixels(new Int32Rect(0, (int)(side * .28), side, 1), row, row.Length, 0);
            int x = (int)Math.Round(side * .215);
            if (row[4 * (x - 1)] > 60 || row[4 * x] < 245 ||
                row[4 * (side - x - 1) + 2] < 245 || row[4 * (side - x) + 2] > 60)
                throw new InvalidOperationException($"About icon edges failed at {scale:P0}");
        }
    }
}
