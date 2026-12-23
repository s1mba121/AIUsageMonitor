using System.Runtime.InteropServices;
using Windows.Management.Deployment;

namespace AIUsage.Desktop;

internal static class CodexPackage
{
    public static string? InstalledPath()
    {
        try
        {
            var packages = new PackageManager().FindPackagesForUser("", "OpenAI.Codex_2p2nqsd0c76g0");
            return packages.FirstOrDefault(p => !p.IsResourcePackage)?.InstalledPath;
        }
        catch (Exception ex) when (ex is COMException or UnauthorizedAccessException or IOException or
            InvalidOperationException or ArgumentException or NotSupportedException)
        {
            return null;
        }
    }
}
