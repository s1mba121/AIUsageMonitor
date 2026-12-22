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
        int? manualPercent = null, int? trayStart = null)
    {
        int end = trayStart is > 0 && trayStart < width ? trayStart.Value : width;
        int last = end - gap - required;
        if (last < gap) return null;
        if (manualPercent is int percent)
            return gap + (int)Math.Round((last - gap) * Math.Clamp(percent, 0, 100) / 100d);

        var rows = occupied.Where(x => x.End > 0 && x.Start < end && x.End > x.Start)
            .OrderBy(x => x.Start).ToArray();
        if (rows.Length == 0) return trayStart.HasValue ? last : null;

        // Prefer the first open slot after the central group of application buttons.
        int cursor = gap;
        int? best = null;
        foreach (var item in rows)
        {
            if (item.Start - gap - cursor >= required)
            {
                if (cursor >= width / 2) return cursor;
                best = item.Start - gap - required;
            }
            cursor = Math.Max(cursor, item.End + gap);
        }
        if (cursor > last) return best;
        return cursor > width / 5 ? cursor : last;
    }
}

public sealed class TaskbarFallback
{
    private int misses;
    public bool Active { get; private set; }

    public void Observe(bool reached, bool native)
    {
        if (reached || !native) misses = 0;
        else if (++misses >= 3) Active = true;
    }

    public void Reset()
    {
        Active = false;
        misses = 0;
    }
}
