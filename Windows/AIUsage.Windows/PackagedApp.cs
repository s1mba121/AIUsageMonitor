using System.Runtime.InteropServices;
using Windows.ApplicationModel;
using Windows.Storage;

namespace AIUsage.Desktop;

internal static class PackagedApp
{
    public static bool IsPackaged { get; }
    public static string? DataDirectory { get; }

    static PackagedApp()
    {
        try
        {
            var cache = ApplicationData.Current.LocalCacheFolder.Path;
            if (string.IsNullOrWhiteSpace(cache) || string.IsNullOrWhiteSpace(Package.Current.Id.FamilyName)) return;
            DataDirectory = Path.Combine(cache, "Local", "AI Usage");
            IsPackaged = true;
        }
        catch (Exception ex) when (ex is InvalidOperationException or COMException or UnauthorizedAccessException or
            IOException or ArgumentException or NotSupportedException or System.Security.SecurityException)
        {
        }
    }
}
