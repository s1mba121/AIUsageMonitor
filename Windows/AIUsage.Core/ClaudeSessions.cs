using System.Globalization;
using System.Text.Json;

namespace AIUsage.Core;

public sealed record ClaudeRateWindow(double UsedPercent, DateTimeOffset ResetsAt)
{
    public bool Active(DateTimeOffset now) => ResetsAt > now;
    public double EffectivePercent(DateTimeOffset now) => Math.Clamp(UsedPercent, 0, 100);
}

public sealed record ClaudeSpendLimit(
    double UsedPercent,
    DateTimeOffset? ResetsAt,
    double? UsedUsd,
    double? LimitUsd,
    string? Period)
{
    public bool Active(DateTimeOffset now) => ResetsAt is null || ResetsAt > now;
    public double EffectivePercent(DateTimeOffset now) => Math.Clamp(UsedPercent, 0, 100);
}

public sealed record ClaudeLimits(
    ClaudeRateWindow? FiveHour = null,
    ClaudeRateWindow? SevenDay = null,
    ClaudeSpendLimit? Spend = null)
{
    public bool Empty => FiveHour is null && SevenDay is null && Spend is null;

    public ClaudeLimits Current(DateTimeOffset now) => new(
        FiveHour is { } five && five.Active(now) ? five : null,
        SevenDay is { } week && week.Active(now) ? week : null,
        Spend is { } spend && spend.Active(now) ? spend : null);
}

public sealed record ClaudeBreakdown(long Input, long CacheWrite, long CacheRead, long Output, int Requests)
{
    public static readonly ClaudeBreakdown Zero = new(0, 0, 0, 0, 0);
    public long Total => Input + CacheWrite + CacheRead + Output;
    public long BilledInput => Input + CacheWrite;
}

public sealed record ClaudePeriodUsage(ClaudeBreakdown Breakdown, Tokens[] Models)
{
    public long Total => Breakdown.Total;
}

public sealed record ClaudeUsageRecord(
    string Key,
    DateTimeOffset Timestamp,
    string Model,
    long Input,
    long CacheWrite,
    long CacheRead,
    long Output,
    string SessionId)
{
    public long Total => Input + CacheWrite + CacheRead + Output;
}

public sealed record ClaudeReadResult(
    ClaudeUsageRecord[] Records,
    ClaudeStatuslineCache? Statusline,
    string Email)
{
    public static readonly ClaudeReadResult Empty = new([], null, "");

    // Session reads are ordered by timestamp, including ties at the window boundary.
    public IEnumerable<ClaudeUsageRecord> Since(DateTimeOffset from)
    {
        int start = 0, end = Records.Length;
        while (start < end)
        {
            int middle = start + (end - start) / 2;
            if (Records[middle].Timestamp < from) start = middle + 1;
            else end = middle;
        }
        return Records.Skip(start);
    }
}

public static class ClaudeUsageMath
{
    public static ClaudePeriodUsage Aggregate(
        IEnumerable<ClaudeUsageRecord> records,
        DateTimeOffset from,
        DateTimeOffset to)
    {
        long input = 0, cacheWrite = 0, cacheRead = 0, output = 0;
        int requests = 0;
        Dictionary<string, long> models = new(StringComparer.Ordinal);
        foreach (var record in records)
        {
            if (record.Timestamp < from || record.Timestamp > to) continue;
            input += record.Input;
            cacheWrite += record.CacheWrite;
            cacheRead += record.CacheRead;
            output += record.Output;
            requests++;
            models[record.Model] = models.GetValueOrDefault(record.Model) + record.Total;
        }
        var grouped = models
            .Where(item => item.Value > 0)
            .Select(item => new Tokens(item.Key, item.Value))
            .OrderByDescending(item => item.Count)
            .ThenBy(item => item.Model, StringComparer.Ordinal)
            .ToArray();
        return new ClaudePeriodUsage(new ClaudeBreakdown(input, cacheWrite, cacheRead, output, requests), grouped);
    }

    public static ActivityDay[] Daily(
        IEnumerable<ClaudeUsageRecord> records,
        DateTimeOffset now,
        int days)
    {
        days = Math.Max(1, days);
        var start = DateOnly.FromDateTime(now.LocalDateTime.Date.AddDays(1 - days));
        long[] totals = new long[days];
        foreach (var record in records)
        {
            if (record.Timestamp > now) continue;
            int index = DateOnly.FromDateTime(record.Timestamp.ToLocalTime().Date).DayNumber - start.DayNumber;
            if (index >= 0 && index < days) totals[index] += record.Total;
        }
        return totals
            .Select((tokens, index) => new ActivityDay(start.AddDays(index), tokens))
            .ToArray();
    }
}

public static class ClaudePaths
{
    private static string? EnvironmentValue(string name, IReadOnlyDictionary<string, string?>? environment) =>
        environment != null
            ? (environment.TryGetValue(name, out var value) ? value : null)
            : Environment.GetEnvironmentVariable(name);

    public static string HomeDirectory(IReadOnlyDictionary<string, string?>? environment = null)
    {
        if (environment != null)
        {
            var supplied = EnvironmentValue("HOME", environment);
            if (!string.IsNullOrWhiteSpace(supplied)) return Path.GetFullPath(supplied);
        }
        else if (!OperatingSystem.IsWindows())
        {
            var home = Environment.GetEnvironmentVariable("HOME");
            if (!string.IsNullOrWhiteSpace(home)) return Path.GetFullPath(home);
        }
        var profile = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        return string.IsNullOrWhiteSpace(profile) ? Path.GetFullPath(".") : Path.GetFullPath(profile);
    }

    public static string ConfigDirectory(
        string? home = null,
        IReadOnlyDictionary<string, string?>? environment = null)
    {
        home ??= HomeDirectory(environment);
        var configured = EnvironmentValue("CLAUDE_CONFIG_DIR", environment)?.Trim();
        if (string.IsNullOrEmpty(configured)) return Path.Combine(home, ".claude");
        string expanded;
        if (configured == "~")
            expanded = home;
        else if (configured.StartsWith("~/", StringComparison.Ordinal) ||
                 configured.StartsWith("~\\", StringComparison.Ordinal))
            expanded = Path.Combine(home, configured[2..]);
        else
            expanded = configured;
        if (!Path.IsPathFullyQualified(expanded)) expanded = Path.Combine(home, expanded);
        return Path.GetFullPath(expanded);
    }
}

public sealed record ClaudeStatuslineCache(
    ClaudeLimits? RateLimits,
    DateTimeOffset? CapturedAt,
    string? ModelName)
{
    public static ClaudeStatuslineCache? Read(string path)
    {
        try
        {
            if (!File.Exists(path)) return null;
            var data = File.ReadAllBytes(path);
            var modified = new DateTimeOffset(File.GetLastWriteTimeUtc(path));
            using var document = JsonDocument.Parse(data);
            if (document.RootElement.ValueKind != JsonValueKind.Object) return null;
            return Parse(document.RootElement, modified);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException)
        {
            return null;
        }
    }

    public static ClaudeStatuslineCache Parse(JsonElement root, DateTimeOffset? capturedAt)
    {
        if (root.ValueKind != JsonValueKind.Object) return new(null, capturedAt, null);
        string? modelName = null;
        var model = root.Get("model");
        if (model.ValueKind == JsonValueKind.Object) modelName = Text(model, "display_name");
        return new(ParseRateLimits(root.Get("rate_limits")), capturedAt, modelName);
    }

    private static ClaudeLimits? ParseRateLimits(JsonElement raw)
    {
        if (raw.ValueKind != JsonValueKind.Object) return null;
        var fiveHour = ParseWindow(raw.Get("five_hour"));
        var sevenDay = ParseWindow(raw.Get("seven_day"));
        var spend = ParseSpend(raw.Get("spend_limit"));
        if (fiveHour is null && sevenDay is null && spend is null) return null;
        return new ClaudeLimits(fiveHour, sevenDay, spend);
    }

    private static ClaudeRateWindow? ParseWindow(JsonElement window)
    {
        if (window.ValueKind != JsonValueKind.Object) return null;
        var used = Number(window, "used_percentage") ?? Number(window, "used_percent");
        var reset = Date(window, "resets_at");
        if (used is not double value || value < 0 || reset is not DateTimeOffset resetAt) return null;
        return new ClaudeRateWindow(value, resetAt);
    }

    private static ClaudeSpendLimit? ParseSpend(JsonElement spend)
    {
        if (spend.ValueKind != JsonValueKind.Object) return null;
        var usedUsd = Number(spend, "used_usd");
        var limitUsd = Number(spend, "limit_usd");
        var used = Number(spend, "used_percentage") ?? Number(spend, "used_percent");
        if (used is null && usedUsd is double usedAmount && limitUsd is double limitAmount && limitAmount > 0)
            used = usedAmount / limitAmount * 100;
        if (used is not double value || value < 0) return null;
        return new ClaudeSpendLimit(value, Date(spend, "resets_at"), usedUsd, limitUsd, Text(spend, "period"));
    }

    private static string? Text(JsonElement node, string key)
    {
        var value = node.Get(key);
        return value.ValueKind == JsonValueKind.String ? value.GetString() : null;
    }

    private static double? Number(JsonElement node, string key)
    {
        var value = node.Get(key);
        if (value.ValueKind != JsonValueKind.Number || !value.TryGetDouble(out var number) || !double.IsFinite(number))
            return null;
        return number;
    }

    private static DateTimeOffset? Date(JsonElement node, string key)
    {
        if (Number(node, key) is not double raw || raw <= 0) return null;
        double seconds = raw > 100_000_000_000 ? raw / 1000 : raw;
        if (seconds <= 0 || seconds > 253_402_300_799) return null;
        double ticks = Math.Round(seconds * TimeSpan.TicksPerSecond);
        if (ticks < 0 || ticks > long.MaxValue) return null;
        return DateTimeOffset.UnixEpoch.AddTicks((long)ticks);
    }
}

public sealed class ClaudeSessions
{
    private sealed class FileState
    {
        public bool Initialized;
        public long Offset;
        public long Size;
        public DateTime Modified;
        public DateTime Created;
        public readonly MemoryStream Pending = new();
        public bool DiscardLine;
        public int LineIndex;
        public readonly Dictionary<string, ClaudeUsageRecord> Records = new(StringComparer.Ordinal);
    }

    private const int MaxLineBytes = 1024 * 1024;
    private readonly string configDirectory;
    private readonly string homeDirectory;
    private ClaudeUsageRecord[]? sortedRecords;
    private readonly Dictionary<string, FileState> files = new(StringComparer.Ordinal);

    public ClaudeSessions()
        : this(ClaudePaths.ConfigDirectory(), ClaudePaths.HomeDirectory())
    {
    }

    public ClaudeSessions(string configDirectory, string homeDirectory)
    {
        this.configDirectory = configDirectory;
        this.homeDirectory = homeDirectory;
    }

    public ClaudeReadResult Read(CancellationToken cancel = default)
    {
        cancel.ThrowIfCancellationRequested();
        HashSet<string> active = new(StringComparer.Ordinal);
        var projects = Path.Combine(configDirectory, "projects");
        if (Directory.Exists(projects))
        {
            var options = new EnumerationOptions
            {
                RecurseSubdirectories = true,
                IgnoreInaccessible = true,
                AttributesToSkip = FileAttributes.ReparsePoint
            };
            try
            {
                foreach (var path in Directory.EnumerateFiles(projects, "*", options))
                {
                    cancel.ThrowIfCancellationRequested();
                    if (!path.EndsWith(".jsonl", StringComparison.OrdinalIgnoreCase)) continue;
                    try
                    {
                        var file = new FileInfo(path);
                        if (!file.Exists) continue;
                        active.Add(file.FullName);
                        ReadFile(file, cancel);
                    }
                    catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
                    {
                    }
                }
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
            }
        }

        foreach (var removed in files.Keys.Where(path => !active.Contains(path)).ToArray())
        {
            files[removed].Pending.Dispose();
            files.Remove(removed);
            sortedRecords = null;
        }

        sortedRecords ??= MergeRecords();
        // Keep the public result independently mutable without rebuilding the index.
        var cache = Path.Combine(configDirectory, "aiusage-statusline.json");
        return new ClaudeReadResult((ClaudeUsageRecord[])sortedRecords.Clone(), ClaudeStatuslineCache.Read(cache),
            ReadEmail(homeDirectory, configDirectory));
    }

    private ClaudeUsageRecord[] MergeRecords()
    {
        var merged = new Dictionary<string, ClaudeUsageRecord>(StringComparer.Ordinal);
        foreach (var state in files.Values)
        {
            foreach (var record in state.Records.Values)
            {
                if (!merged.TryGetValue(record.Key, out var existing) || record.Output >= existing.Output)
                    merged[record.Key] = record;
            }
        }
        return merged.Values
            .OrderBy(record => record.Timestamp)
            .ThenBy(record => record.Key, StringComparer.Ordinal)
            .ToArray();
    }

    private void ReadFile(FileInfo file, CancellationToken cancel)
    {
        var path = file.FullName;
        if (!files.TryGetValue(path, out var state))
        {
            state = new FileState();
            files[path] = state;
        }
        else if (state.Initialized && (file.Length < state.Size ||
            (file.Length == state.Size && file.LastWriteTimeUtc != state.Modified) ||
            file.CreationTimeUtc != state.Created))
        {
            sortedRecords = null;
            state.Pending.Dispose();
            state = new FileState();
            files[path] = state;
        }

        if (file.Length > state.Offset)
        {
            sortedRecords = null;
            using var stream = file.Open(FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            stream.Position = state.Offset;
            byte[] buffer = new byte[65536];
            while (true)
            {
                cancel.ThrowIfCancellationRequested();
                int read = stream.Read(buffer, 0, buffer.Length);
                if (read <= 0) break;
                ProcessChunk(buffer.AsSpan(0, read), path, state);
                state.Offset += read;
            }
            state.Size = stream.Length;
            state.Modified = File.GetLastWriteTimeUtc(path);
            state.Created = File.GetCreationTimeUtc(path);
            state.Initialized = true;
        }
        else
        {
            state.Size = file.Length;
            state.Modified = file.LastWriteTimeUtc;
            state.Created = file.CreationTimeUtc;
            state.Initialized = true;
        }
    }

    private static void ProcessChunk(ReadOnlySpan<byte> chunk, string path, FileState state)
    {
        int start = 0;
        while (start < chunk.Length)
        {
            int relative = chunk[start..].IndexOf((byte)'\n');
            int end = relative < 0 ? chunk.Length : start + relative;
            int length = end - start;
            if (state.Pending.Length + length > MaxLineBytes)
            {
                state.Pending.SetLength(0);
                state.DiscardLine = true;
            }
            if (!state.DiscardLine) state.Pending.Write(chunk.Slice(start, length));
            if (relative < 0) break;
            state.LineIndex++;
            if (!state.DiscardLine && state.Pending.Length > 0)
                ProcessLine(state.Pending.GetBuffer().AsMemory(0, (int)state.Pending.Length), path, state);
            state.Pending.SetLength(0);
            state.DiscardLine = false;
            start = end + 1;
        }
    }

    private static void ProcessLine(ReadOnlyMemory<byte> line, string path, FileState state)
    {
        if (line.Span.IndexOf("\"assistant\""u8) < 0 || line.Span.IndexOf("\"usage\""u8) < 0) return;
        try
        {
            using var document = JsonDocument.Parse(line);
            var row = document.RootElement;
            if (row.ValueKind != JsonValueKind.Object || Parse.Text(row, "type") != "assistant") return;
            if (Boolean(row, "isApiErrorMessage") == true) return;
            var message = row.Get("message");
            if (message.ValueKind != JsonValueKind.Object) return;
            if (Boolean(message, "isApiErrorMessage") == true) return;
            var usage = message.Get("usage");
            if (usage.ValueKind != JsonValueKind.Object) return;
            if (Parse.Date(Parse.Text(row, "timestamp")) is not DateTimeOffset timestamp) return;

            var model = NonEmpty(message, "model") ?? "unknown";
            if (model == "<synthetic>") return;
            long input = Count(usage, "input_tokens");
            long cacheWrite = Count(usage, "cache_creation_input_tokens");
            long cacheRead = Count(usage, "cache_read_input_tokens");
            long output = Count(usage, "output_tokens");
            if (input + cacheWrite + cacheRead + output <= 0) return;

            var messageId = NonEmpty(message, "id");
            var requestId = NonEmpty(row, "requestId") ?? NonEmpty(row, "request_id");
            var key = messageId != null ? "m:" + messageId
                : requestId != null ? "r:" + requestId
                : $"l:{path}:{state.LineIndex}";
            var sessionId = NonEmpty(row, "sessionId") ?? NonEmpty(row, "session_id")
                ?? Path.GetFileNameWithoutExtension(path);
            var record = new ClaudeUsageRecord(key, timestamp, model, input, cacheWrite, cacheRead, output, sessionId);
            if (!state.Records.TryGetValue(key, out var existing) || record.Output >= existing.Output)
                state.Records[key] = record;
        }
        catch (JsonException)
        {
        }
    }

    private static string? NonEmpty(JsonElement node, string key)
    {
        var value = node.Get(key);
        if (value.ValueKind != JsonValueKind.String) return null;
        var text = value.GetString()?.Trim();
        return string.IsNullOrEmpty(text) ? null : text;
    }

    private static bool? Boolean(JsonElement node, string key)
    {
        var value = node.Get(key);
        return value.ValueKind switch
        {
            JsonValueKind.True => true,
            JsonValueKind.False => false,
            _ => null
        };
    }

    private static long Count(JsonElement node, string key)
    {
        var value = node.Get(key);
        return value.ValueKind == JsonValueKind.Number && value.TryGetInt64(out var amount) && amount > 0 ? amount : 0;
    }

    private readonly Dictionary<string, (DateTime Modified, long Size, string Email)> emails = new();

    private string ReadEmail(string home, string config)
    {
        foreach (var path in new[]
        {
            Path.Combine(home, ".claude.json"),
            Path.Combine(config, ".claude.json")
        })
        {
            try
            {
                var file = new FileInfo(path);
                if (!file.Exists)
                {
                    emails.Remove(path);
                    continue;
                }
                if (emails.TryGetValue(path, out var cached) &&
                    cached.Modified == file.LastWriteTimeUtc && cached.Size == file.Length)
                {
                    if (cached.Email.Length > 0) return cached.Email;
                    continue;
                }
                using var document = JsonDocument.Parse(File.ReadAllBytes(path));
                var email = document.RootElement.Get("oauthAccount").Get("emailAddress");
                var text = email.ValueKind == JsonValueKind.String ? email.GetString()! : "";
                emails[path] = (file.LastWriteTimeUtc, file.Length, text);
                if (text.Length > 0) return text;
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException)
            {
            }
        }
        return "";
    }
}
