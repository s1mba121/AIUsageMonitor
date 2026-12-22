using System.Globalization;
using System.Text.Json;

namespace AIUsage.Desktop;

internal sealed record Options(bool Russian, int Seconds, int Days, bool Pin, bool Floating, bool Alerts)
{
    public TaskbarProviders Providers { get; init; } = TaskbarProviders.Both;
    public bool UseOverlay { get; init; } = true;
    public int? Position { get; init; }

    private static readonly string PathName = Path.Combine(Environment.GetFolderPath(
        Environment.SpecialFolder.LocalApplicationData), "AI Usage", "settings.json");

    public static Options Load(bool demo)
    {
        if (!demo)
        {
            try
            {
                var value = JsonSerializer.Deserialize<Options>(File.ReadAllText(PathName));
                if (value is { Seconds: 30 or 60 or 300, Days: 7 or 30 })
                    return Enum.IsDefined(value.Providers) ? value : value with { Providers = TaskbarProviders.Both };
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException) { }
        }
        return new(CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "ru", 60, 7, true, false, false);
    }

    public bool Save()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(PathName)!);
            File.WriteAllText(PathName + ".tmp", JsonSerializer.Serialize(this));
            File.Move(PathName + ".tmp", PathName, true);
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { return false; }
    }
}
