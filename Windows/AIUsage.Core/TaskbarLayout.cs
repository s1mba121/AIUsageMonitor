namespace AIUsage.Core;

public readonly record struct SpanX(int Start, int End);

public static class TaskbarLayout
{
    // All coordinates are physical pixels relative to the primary taskbar.
    public static int? Place(int width, int required, int gap, IEnumerable<SpanX> occupied)
    {
        int cursor = gap;
        int? best = null;
        bool found = false;
        foreach (var item in occupied.OrderBy(x => x.Start))
        {
            if (item.End <= 0 || item.Start >= width || item.End <= item.Start) continue;
            found = true;
            if (item.Start - gap - cursor >= required) best = item.Start - gap - required;
            cursor = Math.Max(cursor, item.End + gap);
        }
        if (!found) return null;
        return width - gap - cursor >= required ? width - gap - required : best;
    }
}
