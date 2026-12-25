namespace AIUsage.Core;

public readonly record struct SpanX(int Start, int End);

public static class TaskbarLayout
{
    public static int? VerticalPosition(int top, int bottom, int screenTop, int screenBottom, int height)
    {
        int visibleTop = Math.Max(top, screenTop);
        int visibleBottom = Math.Min(bottom, screenBottom);
        int space = visibleBottom - visibleTop;
        if (space < height || height <= 0) return null;
        return visibleTop + (space - height) / 2;
    }

    // All coordinates are physical pixels relative to the primary taskbar.
    public static int? Place(int width, int required, int gap, IEnumerable<SpanX> occupied,
        int? manualPercent = null, int? trayStart = null, bool fromRight = false)
    {
        int end = trayStart is > 0 && trayStart < width ? trayStart.Value : width;
        int last = end - gap - required;
        if (last < gap) return null;
        if (manualPercent is int percent)
            return gap + (int)Math.Round((last - gap) * Math.Clamp(percent, 0, 100) / 100d);

        var rows = occupied.Where(x => x.End > 0 && x.Start < end && x.End > x.Start)
            .OrderBy(x => x.Start).ToArray();
        if (rows.Length == 0 && !trayStart.HasValue) return null;

        if (fromRight)
        {
            // The free space closest to the tray.
            int spot = last;
            foreach (var item in rows.OrderByDescending(x => x.End))
            {
                if (item.Start - gap >= spot + required) continue;
                if (item.End + gap <= spot) break;
                spot = item.Start - gap - required;
                if (spot < gap) return null;
            }
            return spot;
        }

        int cursor = gap;
        foreach (var item in rows)
        {
            if (item.Start - gap - cursor >= required) return cursor;
            cursor = Math.Max(cursor, item.End + gap);
            if (cursor > last) return null;
        }
        return cursor;
    }
}