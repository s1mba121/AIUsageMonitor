using System.Security.Cryptography;
using System.Text;
using Microsoft.Win32;

namespace AIUsage.Desktop;

internal static class WindowsIntegration
{
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string Name = "AI Usage";
    private static readonly string TokenFile = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), Name, "cursor.dat");
    private static string Command => $"\"{Environment.ProcessPath}\" --background";
    public static bool CanStart => string.Equals(Path.GetFileName(Environment.ProcessPath),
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

    public static bool SetStartup(bool enable)
    {
        if (!CanStart) return false;
        try
        {
            using var key = Registry.CurrentUser.CreateSubKey(RunKey);
            if (enable) key.SetValue(Name, Command);
            else key.DeleteValue(Name, false);
            return true;
        }
        catch (Exception ex) when (IsAccessError(ex)) { return false; }
    }

    public static string? ReadToken(out bool failed)
    {
        failed = false;
        if (!File.Exists(TokenFile)) return null;
        try
        {
            var bytes = ProtectedData.Unprotect(File.ReadAllBytes(TokenFile), null, DataProtectionScope.CurrentUser);
            try { return Encoding.UTF8.GetString(bytes); }
            finally { CryptographicOperations.ZeroMemory(bytes); }
        }
        catch (Exception ex) when (IsAccessError(ex)) { failed = true; return null; }
    }

    public static bool StoreToken(string? token)
    {
        try
        {
            if (token == null)
            {
                if (File.Exists(TokenFile)) File.Delete(TokenFile);
                return true;
            }
            Directory.CreateDirectory(Path.GetDirectoryName(TokenFile)!);
            var bytes = Encoding.UTF8.GetBytes(token);
            try
            {
                var encrypted = ProtectedData.Protect(bytes, null, DataProtectionScope.CurrentUser);
                File.WriteAllBytes(TokenFile + ".tmp", encrypted);
                File.Move(TokenFile + ".tmp", TokenFile, true);
            }
            finally { CryptographicOperations.ZeroMemory(bytes); }
            return true;
        }
        catch (Exception ex) when (IsAccessError(ex)) { return false; }
    }

    private static bool IsAccessError(Exception ex) =>
        ex is IOException or UnauthorizedAccessException or CryptographicException or System.Security.SecurityException;
}
