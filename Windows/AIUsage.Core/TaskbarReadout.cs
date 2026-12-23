using System.Globalization;

namespace AIUsage.Core;

public enum TaskbarProviders { Both, Cursor, Codex }

public sealed record TaskbarReadout(string? CursorText, string? CodexText, string Tooltip, double? Peak)
{
    public static TaskbarReadout Create(TaskbarProviders providers, Limits cursor, Limits codex, bool russian, bool remaining = false)
    {
        var culture = CultureInfo.GetCultureInfo(russian ? "ru-RU" : "en-US");
        string Percent(Limit? value, string format) =>
            value == null ? "—" : (remaining ? Math.Clamp(100 - value.Used, 0, 100) : value.Used).ToString(format, culture) + "%";

        string? cursorText = null, codexText = null;
        var hints = new List<string>();
        double? peak = null;
        if (providers != TaskbarProviders.Codex)
        {
            cursorText = Percent(cursor.Primary, "F1");
            hints.Add($"Cursor {cursorText}");
            peak = cursor.Primary?.Used;
        }
        if (providers != TaskbarProviders.Cursor)
        {
            string primary = Percent(codex.Primary, "F0");
            string weekly = Percent(codex.Weekly, "F0");
            codexText = (codex.Primary, codex.Weekly) switch
            {
                (not null, not null) => $"{primary} · {weekly}",
                (null, not null) => (russian ? "нед " : "wk ") + weekly,
                _ => primary
            };
            var shortLabel = russian ? "5 ч" : "5h";
            var weekLabel = russian ? "нед." : "week";
            hints.Add($"Codex {shortLabel} {Percent(codex.Primary, "0.#")} / {weekLabel} {Percent(codex.Weekly, "0.#")}");
            peak = new[] { peak, codex.Primary?.Used, codex.Weekly?.Used }.Max();
        }
        var label = remaining ? (russian ? "Осталось · " : "Remaining · ") : "";
        return new(cursorText, codexText, label + string.Join("   ", hints), peak);
    }
}
