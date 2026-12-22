using System.Text.Json;

namespace AIUsage.Core;

public sealed class Sessions(string home)
{
    private record Entry(DateTimeOffset Date, Tokens Tokens);
    private sealed class Log
    {
        public long Offset;
        public long Size;
        public DateTime Modified;
        public List<Entry> Entries = [];
        public bool HasUsageRecords;
        public DateTimeOffset? Observed;
        public Limits Limits = new(null);
        public string Model = "—";
    }

    private readonly Dictionary<string, Log> logs = new();

    public Usage Read(DateTimeOffset now, int days, CancellationToken cancel)
    {
        HashSet<string> active = [];
        var options = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true,
            AttributesToSkip = FileAttributes.ReparsePoint };
        foreach (var name in new[] { "sessions", "archived_sessions" })
        {
            var directory = new DirectoryInfo(Path.Combine(home, name));
            if (!directory.Exists) continue;
            foreach (var file in directory.EnumerateFiles("*.jsonl", options))
            {
                cancel.ThrowIfCancellationRequested();
                try
                {
                    if (file.LastWriteTimeUtc < now.UtcDateTime.AddDays(-31)) continue;
                    active.Add(file.FullName);
                    if (!logs.TryGetValue(file.FullName, out var log) || file.Length < log.Size ||
                        (file.Length == log.Size && file.LastWriteTimeUtc != log.Modified))
                        logs[file.FullName] = log = new Log();
                    if (file.Length != log.Size)
                        ReadChanges(file, log, now.AddDays(-31), cancel);
                }
                catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
            }
        }
        foreach (var removed in logs.Keys.Except(active).ToArray()) logs.Remove(removed);
        var latest = logs.Values.OrderByDescending(x => x.Observed).FirstOrDefault();
        var start = now.ToLocalTime().Date.AddDays(1 - days);
        var daily = new long[days];
        var items = new List<Tokens>();
        foreach (var log in logs.Values)
        {
            cancel.ThrowIfCancellationRequested();
            foreach (var entry in log.Entries)
            {
                if (entry.Date > now) continue;
                int index = (entry.Date.ToLocalTime().Date - start).Days;
                if (index < 0 || index >= days) continue;
                daily[index] += entry.Tokens.Count;
                items.Add(entry.Tokens);
            }
        }
        var totals = items.Count == 0 ? null : new Totals(Parse.Group(items))
        {
            Daily = daily.Select((count, i) => new ActivityDay(DateOnly.FromDateTime(start.AddDays(i)), count)).ToArray()
        };
        return new(latest?.Limits ?? new(null), totals,
            logs.Count > 0 ? Status.Local : Status.Disconnected, latest?.Observed);
    }

    private static void ReadChanges(FileInfo file, Log log, DateTimeOffset cutoff, CancellationToken cancel)
    {
        using var stream = file.Open(FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        stream.Position = log.Offset;
        byte[] buffer = new byte[65536];
        using var line = new MemoryStream();
        bool skip = false;
        // Only commit complete lines. Codex may still be writing the final record.
        while (stream.Position < file.Length)
        {
            cancel.ThrowIfCancellationRequested();
            int read = stream.Read(buffer, 0, (int)Math.Min(buffer.Length, file.Length - stream.Position));
            if (read == 0) break;
            int start = 0;
            while (start < read)
            {
                int end = Array.IndexOf(buffer, (byte)'\n', start, read - start);
                int length = (end < 0 ? read : end) - start;
                skip |= line.Length + length > 1024 * 1024;
                if (!skip) line.Write(buffer, start, length);
                if (end < 0) break;
                if (!skip) ParseLine(line.GetBuffer().AsMemory(0, (int)line.Length), log, cutoff);
                skip = false;
                line.SetLength(0);
                start = end + 1;
                log.Offset = stream.Position - read + start;
            }
        }
        log.Size = file.Length;
        log.Modified = file.LastWriteTimeUtc;
    }

    private static void ParseLine(ReadOnlyMemory<byte> line, Log log, DateTimeOffset cutoff)
    {
        if (line.Span.IndexOf("\"token_usage_record\""u8) < 0 && line.Span.IndexOf("\"rate_limits\""u8) < 0
            && line.Span.IndexOf("\"token_count\""u8) < 0 && line.Span.IndexOf("\"turn_context\""u8) < 0) return;
        try
        {
            using var json = JsonDocument.Parse(line);
            var row = json.RootElement;
            var payload = row.Get("payload");
            if (row.Text("type") == "turn_context") { log.Model = payload.Text("model") ?? "—"; return; }
            if (Parse.Date(row.Text("timestamp")) is not DateTimeOffset date || date < cutoff) return;
            var type = row.Text("type");
            if (type == "event_msg")
            {
                var limits = Parse.Codex(payload.Get("rate_limits"));
                if (!limits.Empty && (log.Observed is null || date >= log.Observed))
                    (log.Limits, log.Observed) = (limits, date);
            }
            var usage = type == "token_usage_record" ? payload.Get("usage")
                : type == "event_msg" && payload.Text("type") == "token_count"
                    ? payload.Get("info").Get("last_token_usage") : default;
            var count = usage.Count("total_tokens") ?? (usage.Count("input_tokens") ?? 0) + (usage.Count("output_tokens") ?? 0);
            if (count <= 0) return;
            // Some sessions mirror usage records in legacy token_count events.
            if (type == "token_usage_record" && !log.HasUsageRecords)
            {
                log.HasUsageRecords = true;
                log.Entries.Clear();
            }
            if (type == "token_usage_record" || !log.HasUsageRecords)
                log.Entries.Add(new(date, new(payload.Text("model") ?? log.Model, count)));
        }
        catch (JsonException) { }
    }
}
