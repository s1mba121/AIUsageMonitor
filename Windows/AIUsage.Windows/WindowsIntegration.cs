using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using Microsoft.Win32;
using Windows.ApplicationModel;

namespace AIUsage.Desktop;

internal enum StartupState { Enabled, Disabled, DisabledByUser, DisabledByPolicy, Unavailable }

internal enum StartupChangeResult { Success, DisabledByUser, DisabledByPolicy, Unavailable, Failed }

internal static class WindowsIntegration
{
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string Name = "AI Usage";
    private const string StartupTaskId = "AIUsageStartup";
    private static string Command => $"\"{Environment.ProcessPath}\" --background";
    public static bool CanStart => PackagedApp.IsPackaged || string.Equals(Path.GetFileName(Environment.ProcessPath),
        "AIUsage.exe", StringComparison.OrdinalIgnoreCase);

    public static bool StartsAtLogin()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunKey);
            return string.Equals(key?.GetValue(Name) as string, Command, StringComparison.OrdinalIgnoreCase);
        }
        catch (Exception ex) when (IsAccessError(ex)) { return false; }
    }

    private static bool SetRunEntry(bool enable)
    {
        try
        {
            using var key = Registry.CurrentUser.CreateSubKey(RunKey);
            if (enable) key.SetValue(Name, Command);
            else key.DeleteValue(Name, false);
            return true;
        }
        catch (Exception ex) when (IsAccessError(ex)) { return false; }
    }

    public static async Task<StartupState> GetStartupStateAsync()
    {
        if (!PackagedApp.IsPackaged)
            return !CanStart ? StartupState.Unavailable : StartsAtLogin() ? StartupState.Enabled : StartupState.Disabled;
        try
        {
            var task = await StartupTask.GetAsync(StartupTaskId);
            return task == null ? StartupState.Unavailable : MapStartupState(task.State);
        }
        catch (Exception ex) when (IsStartupError(ex)) { return StartupState.Unavailable; }
    }

    public static async Task<StartupChangeResult> SetStartupAsync(bool enable)
    {
        if (!PackagedApp.IsPackaged)
        {
            if (!CanStart) return StartupChangeResult.Unavailable;
            return SetRunEntry(enable) ? StartupChangeResult.Success : StartupChangeResult.Failed;
        }
        try
        {
            var task = await StartupTask.GetAsync(StartupTaskId);
            if (task == null) return StartupChangeResult.Unavailable;
            if (!enable)
            {
                task.Disable();
                return StartupChangeResult.Success;
            }
            return (await task.RequestEnableAsync()) switch
            {
                StartupTaskState.Enabled or StartupTaskState.EnabledByPolicy => StartupChangeResult.Success,
                StartupTaskState.DisabledByUser => StartupChangeResult.DisabledByUser,
                StartupTaskState.DisabledByPolicy => StartupChangeResult.DisabledByPolicy,
                _ => StartupChangeResult.Failed
            };
        }
        catch (Exception ex) when (IsStartupError(ex)) { return StartupChangeResult.Unavailable; }
    }

    private static StartupState MapStartupState(StartupTaskState state) => state switch
    {
        StartupTaskState.Enabled or StartupTaskState.EnabledByPolicy => StartupState.Enabled,
        StartupTaskState.DisabledByUser => StartupState.DisabledByUser,
        StartupTaskState.DisabledByPolicy => StartupState.DisabledByPolicy,
        _ => StartupState.Disabled
    };

    public static string? ReadToken(out bool failed)
    {
        failed = false;
        var file = AppData.TokenPath;
        if (!File.Exists(file)) return null;
        try
        {
            var bytes = ProtectedData.Unprotect(File.ReadAllBytes(file), null, DataProtectionScope.CurrentUser);
            try { return Encoding.UTF8.GetString(bytes); }
            finally { CryptographicOperations.ZeroMemory(bytes); }
        }
        catch (Exception ex) when (IsAccessError(ex)) { failed = true; return null; }
    }

    public static bool StoreToken(string? token)
    {
        var file = AppData.TokenPath;
        try
        {
            if (token == null)
            {
                if (File.Exists(file)) File.Delete(file);
                return true;
            }
            Directory.CreateDirectory(Path.GetDirectoryName(file)!);
            var bytes = Encoding.UTF8.GetBytes(token);
            try
            {
                var encrypted = ProtectedData.Protect(bytes, null, DataProtectionScope.CurrentUser);
                File.WriteAllBytes(file + ".tmp", encrypted);
                File.Move(file + ".tmp", file, true);
            }
            finally { CryptographicOperations.ZeroMemory(bytes); }
            return true;
        }
        catch (Exception ex) when (IsAccessError(ex)) { return false; }
    }

    private static bool IsAccessError(Exception ex) =>
        ex is IOException or UnauthorizedAccessException or CryptographicException or System.Security.SecurityException;

    private static bool IsStartupError(Exception ex) =>
        ex is COMException or UnauthorizedAccessException or InvalidOperationException or NotSupportedException or
            IOException or ArgumentException or System.Security.SecurityException;
}
