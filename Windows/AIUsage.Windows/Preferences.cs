using System.Globalization;
using System.Text.Json;

namespace AIUsage.Desktop;

internal sealed record Options(bool Russian, int Seconds, int Days, bool Pin, bool Alerts)
{
    public TaskbarProviders Providers { get; init; } = TaskbarProviders.Both;
    public bool Remaining { get; init; }
    public int? Position { get; init; }

    public static Options Load(bool demo)
    {
        if (!demo)
        {
            try
            {
                var value = JsonSerializer.Deserialize<Options>(File.ReadAllText(AppData.SettingsPath));
                if (value is { Seconds: 30 or 60 or 300, Days: 7 or 30 })
                    return Enum.IsDefined(value.Providers) ? value : value with { Providers = TaskbarProviders.Both };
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

    // Packaged builds keep data in LocalCache\Local\AI Usage. Reads through the legacy
    // path merge in the real %LOCALAPPDATA% folder, so an existing installation can be
    // imported once without overwriting files already saved by the Store build.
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
