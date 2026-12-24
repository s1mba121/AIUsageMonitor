using System.Globalization;

namespace AIUsage.Core;

public sealed record TaskbarEntry(string ProviderId, string Text, string Tooltip, double? Peak);

public sealed record TaskbarReadout(IReadOnlyList<TaskbarEntry> Entries, string Tooltip, double? Peak)
{
    public bool SameAs(TaskbarReadout other) =>
        Tooltip == other.Tooltip && Peak == other.Peak && Entries.SequenceEqual(other.Entries);

    public static TaskbarReadout Create(IEnumerable<TaskbarEntry> entries, bool russian, bool remaining = false)
    {
        var visible = entries.ToArray();
        var label = remaining ? (russian ? "Осталось · " : "Remaining · ") : "";
        double? peak = null;
        foreach (var entry in visible)
            if (entry.Peak is double value && (peak == null || value > peak)) peak = value;
        return new(visible, label + string.Join("   ", visible.Select(x => x.Tooltip)), peak);
    }

    public static string Percent(Limit? value, string format, bool russian, bool remaining = false)
    {
        var culture = CultureInfo.GetCultureInfo(russian ? "ru-RU" : "en-US");
        if (value == null) return "—";
        var used = remaining ? Math.Clamp(100 - value.Used, 0, 100) : value.Used;
        return used.ToString(format, culture) + "%";
    }
}
