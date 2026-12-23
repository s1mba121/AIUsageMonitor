using System.ComponentModel;
using System.Diagnostics;

try
{
    var folder = AppContext.BaseDirectory;
    var app = Path.Combine(folder, "AIUsage.exe");
    if (!File.Exists(app)) return 1;
    using var process = Process.Start(new ProcessStartInfo(app, "--background")
    {
        UseShellExecute = false,
        WorkingDirectory = folder
    });
    return process == null ? 1 : 0;
}
catch (Exception ex) when (ex is Win32Exception or IOException or UnauthorizedAccessException)
{
    return 1;
}
