using System.Globalization;
using System.Text.Json;

namespace AIUsage.Core;

public record Limit(double Used, DateTimeOffset? Reset)
{
    public bool Active(DateTimeOffset now) => Reset is null || Reset > now;
    public string Percent => $"{Used:0.#}%";
}

public record Limits(Limit? Primary, Limit? Weekly = null, string? Plan = null, string? Credits = null)
{
    public Limits Current(DateTimeOffset now) => this with
    {
        Primary = Primary?.Active(now) == true ? Primary : null,
        Weekly = Weekly?.Active(now) == true ? Weekly : null
    };

    public bool Empty => Primary is null && Weekly is null;
}

public record Tokens(string Model, long Count);
public record ActivityDay(DateOnly Date, long Tokens);
public record Totals(Tokens[] Models, long? Requests = null, double? Cost = null, long? Reported = null)
{
    public ActivityDay[] Daily { get; init; } = [];
    public long Count => Reported ?? Models.Sum(x => x.Count);
}

public enum Status { Loading, Live, Local, Disconnected, Failed, Demo, Unauthorized, Cached }
public record Usage(Limits Limits, Totals? Totals, Status Status, DateTimeOffset? Observed = null)
{
    public bool FromDesktop { get; init; }
    public static Usage Missing(Status reason) => new(new(null), null, reason);
    public Usage OnRefresh(Usage next, DateTimeOffset now)
    {
        if (next.Status != Status.Failed || Observed == null || Visible(now).Empty ||
            Status is not (Status.Live or Status.Cached)) return next;
        return this with { Status = Status.Cached };
    }

    public Limits Visible(DateTimeOffset now) =>
        Observed is { } time && time <= now.AddHours(-1) ? new(null) : Limits.Current(now);
}

public sealed class Threshold
{
    private Limit? last;
    private double peak;
    public bool Crossed(Limit? value) => Crossed(value, [80, 90, 100], out _);

    public bool Crossed(Limit? value, double[] levels, out bool restored)
    {
        restored = false;
        if (value is null) return false;
        var previous = last;
        last = value;
        bool newWindow = previous?.Reset is { } oldEnd && value.Reset is { } newEnd
            && (oldEnd - newEnd).Duration() > TimeSpan.FromMinutes(1);
        restored = newWindow && previous?.Used >= 80 && value.Used < 80;
        if (newWindow || (value.Reset == null && value.Used < 80)) peak = 0;
        bool crossed = levels.Any(level => peak < level && value.Used >= level);
        peak = Math.Max(peak, value.Used);
        return crossed;
    }
}

public sealed class NotificationHistory
{
    private readonly Dictionary<string, DateTimeOffset> sent = new();

    public bool Once(string key, DateTimeOffset reset)
    {
        if (sent.TryGetValue(key, out var last) && (last - reset).Duration() < TimeSpan.FromMinutes(10)) return false;
        sent[key] = reset;
        return true;
    }

    public static readonly TimeSpan ReminderLead = TimeSpan.FromMinutes(5);

    public bool RemindSoon(string key, DateTimeOffset reset, DateTimeOffset now) =>
        reset > now && reset - now <= ReminderLead && Once(key + "/soon", reset);
}

public sealed class Forecast
{
    private readonly System.Collections.Generic.List<(DateTimeOffset At, double Used)> samples = new();
    private DateTimeOffset end;

    public TimeSpan? Left(Limit? value, DateTimeOffset now)
    {
        if (value?.Reset is not { } reset || value.Used >= 100) return null;
        if ((reset - end).Duration() > TimeSpan.FromMinutes(10) || samples.Count > 0 && value.Used < samples[^1].Used)
            samples.Clear();
        end = reset;
        samples.Add((now, value.Used));
        samples.RemoveAll(x => now - x.At > TimeSpan.FromMinutes(45));
        var span = now - samples[0].At;
        double grown = value.Used - samples[0].Used;
        if (span < TimeSpan.FromMinutes(10) || grown < 3) return null;
        var left = span * ((100 - value.Used) / grown);
        return now + left < reset - TimeSpan.FromMinutes(5) ? left : null;
    }
}

public static class Parse
{
    internal static JsonElement Get(this JsonElement node, string key) =>
        node.ValueKind == JsonValueKind.Object && node.TryGetProperty(key, out var value) ? value : default;

    internal static string? Text(this JsonElement node, string key) =>
        node.Get(key).ValueKind is JsonValueKind.Number or JsonValueKind.String ? node.Get(key).ToString() : null;

    internal static double? Number(this JsonElement node, string key) =>
        double.TryParse(node.Text(key), NumberStyles.Float, CultureInfo.InvariantCulture, out var n)
        && double.IsFinite(n) && n >= 0 ? n : null;

    internal static long? Count(this JsonElement node, string key) =>
        long.TryParse(node.Text(key), out var n) && n >= 0 ? n : null;

    internal static DateTimeOffset? Date(string? date) =>
        DateTimeOffset.TryParse(date, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var time) ? time : null;

    internal static DateTimeOffset? Millis(long? time) =>
        time is > 0 and <= 253402300799999 ? DateTimeOffset.FromUnixTimeMilliseconds(time.Value) : null;

    public static Limits Cursor(JsonElement sand, JsonElement period)
    {
        if (sand.Number("usagePercent") is double pool)
            return new(new(pool, Date(sand.Text("nextResetTimestampUtc"))), Plan: sand.Text("cursorPlanName") ?? "Grok");
        return new(period.Get("planUsage").Number("totalPercentUsed") is double used
            ? new(used, Millis(period.Count("billingCycleEnd"))) : null);
    }

    public static Totals Aggregate(JsonElement data, long? requests)
    {
        var items = new List<Tokens>();
        if (data.Get("aggregations").ValueKind == JsonValueKind.Array)
            foreach (var row in data.Get("aggregations").EnumerateArray())
                items.Add(new(row.Text("modelIntent") ?? "—", (row.Count("inputTokens") ?? 0)
                    + (row.Count("outputTokens") ?? 0) + (row.Count("cacheReadTokens") ?? 0)));
        long? total = data.Count("totalInputTokens") is long input && data.Count("totalOutputTokens") is long output
            ? input + output + (data.Count("totalCacheReadTokens") ?? 0) : null;
        return new(Group(items), requests, data.Number("totalCostCents") / 100, total);
    }

    internal static Tokens[] Group(IEnumerable<Tokens> items) => items.GroupBy(x => x.Model)
        .Select(g => new Tokens(g.Key, g.Sum(x => x.Count))).Where(x => x.Count > 0)
        .OrderByDescending(x => x.Count).ToArray();

    public static Limits Codex(JsonElement data)
    {
        var node = data.Get("rateLimitsByLimitId").Get("codex");
        if (node.ValueKind != JsonValueKind.Object) node = data.Get("rateLimits");
        if (node.ValueKind != JsonValueKind.Object) node = data;
        var first = node.Get("primary");
        var second = node.Get("secondary");
        if (first.Number("windowDurationMins") == 10080 || first.Number("window_minutes") == 10080)
            (first, second) = (second, first);
        return new(Window(first), Window(second), node.Text("planType") ?? node.Text("plan_type"),
            node.Get("credits").Text("balance"));
    }

    private static Limit? Window(JsonElement node)
    {
        var used = node.Number("usedPercent") ?? node.Number("used_percent");
        var unix = node.Count("resetsAt") ?? node.Count("resets_at");
        return used is double n && unix is > 0 and <= 253402300799
            ? new(n, DateTimeOffset.FromUnixTimeSeconds(unix.Value)) : null;
    }
}