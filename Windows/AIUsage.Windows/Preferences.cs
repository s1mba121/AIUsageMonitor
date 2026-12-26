using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace AIUsage.Desktop;

internal enum TaskbarProviders { Both, Cursor, Codex }

internal sealed record Options(bool Russian, int Seconds, int Days, bool Pin, bool Alerts)
{
    public string[] HiddenProviderIds { get; init; } = [];
    [JsonPropertyName("Providers")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public TaskbarProviders? LegacyProviders { get; init; }
    public bool Remaining { get; init; }
    public string[]? Slots { get; init; }
    public string? Theme { get; init; }
    public string? Screen { get; init; }
    public bool HideTray { get; init; }
    public string? MainScreen { get; init; }
    public int? ToastPlace { get; init; }
    public string? ToastScreen { get; init; }
    public bool Skip80 { get; init; }
    public bool Skip90 { get; init; }
    public bool Skip100 { get; init; }
    public bool SkipRestored { get; init; }
    public bool Silent { get; init; }
    public int? Volume { get; init; }
    public int? ToastSeconds { get; init; }
    public int? ForecastMinutes { get; init; }
    public bool SkipSoon { get; init; }
    public bool SkipWeekly { get; init; }
    public bool SkipUpdate { get; init; }
    public string? NotifiedVersion { get; init; }
    public bool AlignRight { get; init; }
    public int? Position { get; init; }

    public bool ShowsProvider(string id) => !HiddenProviderIds.Contains(id, StringComparer.OrdinalIgnoreCase);

    public Options SetProviderVisible(string id, bool visible)
    {
        var hidden = HiddenProviderIds.Where(x => !string.Equals(x, id, StringComparison.OrdinalIgnoreCase)).ToHashSet();
        if (!visible) hidden.Add(id);
        return this with { HiddenProviderIds = hidden.OrderBy(x => x, StringComparer.OrdinalIgnoreCase).ToArray() };
    }

    public static Options? Parse(string json)
    {
        var value = JsonSerializer.Deserialize<Options>(json);
        if (value is not { Seconds: 30 or 60 or 300, Days: 7 or 30 }) return null;
        var hidden = value.HiddenProviderIds ?? [];
        if (value.LegacyProviders is TaskbarProviders legacy && Enum.IsDefined(legacy))
        {
            hidden = legacy switch
            {
                TaskbarProviders.Cursor => ["codex"],
                TaskbarProviders.Codex => ["cursor"],
                _ => []
            };
        }
        var screen = value.ToastScreen;
        return value with
        {
            HiddenProviderIds = hidden,
            LegacyProviders = null,
            ToastPlace = value.ToastPlace is >= 0 and <= 5 ? value.ToastPlace : null,
            ToastSeconds = value.ToastSeconds is 4 or 6 or 10 or 15 ? value.ToastSeconds : null,
            Volume = value.Volume is >= 0 and <= 100 ? value.Volume : null,
            ForecastMinutes = value.ForecastMinutes is 0 or 30 or 60 or 120 ? value.ForecastMinutes : null,
            ToastScreen = screen == "*" || (screen is { Length: > 4 and <= 32 } &&
                screen.StartsWith(@"\\.\", StringComparison.Ordinal) && !screen.Any(char.IsControl)) ? screen : null
        };
    }

    public static Options Load(bool demo)
    {
        if (!demo)
        {
            try
            {
                if (Parse(File.ReadAllText(AppData.SettingsPath)) is Options value) return value;
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException) { }
        }
        return new(CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "ru", 60, 7, true, false);
    }

    public bool Save()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(AppData.SettingsPath)!);
            File.WriteAllText(AppData.SettingsPath + ".tmp", JsonSerializer.Serialize(this));
            File.Move(AppData.SettingsPath + ".tmp", AppData.SettingsPath, true);
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { return false; }
    }
}

internal static class AppData
{
    public const string SettingsFileName = "settings.json";
    public const string TokenFileName = "cursor.dat";
    private const string MigrationMarker = ".migrated-v1";

    public static string LegacyDirectory { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AI Usage");
    public static string Directory { get; private set; } = LegacyDirectory;
    public static string SettingsPath => Path.Combine(Directory, SettingsFileName);
    public static string TokenPath => Path.Combine(Directory, TokenFileName);
    public static string UpdatesDirectory => Path.Combine(Directory, "Updates");

    public static void UseDirectory(string directory)
    {
        if (!string.IsNullOrWhiteSpace(directory) && Path.IsPathFullyQualified(directory))
            Directory = directory;
    }

    public static bool MigrateFrom(string legacyDirectory, string dataDirectory)
    {
        try
        {
            if (!Path.IsPathFullyQualified(legacyDirectory) || !Path.IsPathFullyQualified(dataDirectory)) return false;
            if (string.Equals(Path.TrimEndingDirectorySeparator(Path.GetFullPath(legacyDirectory)),
                    Path.TrimEndingDirectorySeparator(Path.GetFullPath(dataDirectory)), StringComparison.OrdinalIgnoreCase))
                return false;
            var marker = Path.Combine(dataDirectory, MigrationMarker);
            if (File.Exists(marker)) return false;

            bool migrated = false;
            foreach (var name in new[] { SettingsFileName, TokenFileName })
            {
                var source = Path.Combine(legacyDirectory, name);
                var target = Path.Combine(dataDirectory, name);
                if (File.Exists(target) || !File.Exists(source)) continue;
                System.IO.Directory.CreateDirectory(dataDirectory);
                var temporary = target + ".migrating";
                File.Copy(source, temporary, true);
                File.Move(temporary, target, false);
                migrated = true;
            }

            System.IO.Directory.CreateDirectory(dataDirectory);
            File.WriteAllText(Path.Combine(dataDirectory, MigrationMarker), "1");
            return migrated;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or NotSupportedException or ArgumentException)
        {
            return false;
        }
    }
}