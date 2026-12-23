namespace AIUsage.Core;

public static class CodexDesktop
{
    public static IEnumerable<string> Executables(string localData, string? package)
    {
        if (package != null && Path.IsPathFullyQualified(package))
        {
            var resources = Path.Combine(package, "app", "resources");
            yield return Path.Combine(resources, "codex.exe");
            yield return Path.Combine(resources, "bin", "codex.exe");
        }
        if (!Path.IsPathFullyQualified(localData)) yield break;
        var bin = Path.Combine(localData, "OpenAI", "Codex", "bin");
        yield return Path.Combine(bin, "codex.exe");
        string[] versions;
        try
        {
            var options = new EnumerationOptions { AttributesToSkip = FileAttributes.ReparsePoint, IgnoreInaccessible = true };
            versions = Directory.EnumerateDirectories(bin, "*", options)
                .Where(dir => Path.GetFileName(dir) is { Length: >= 8 and <= 64 } name && name.All(Uri.IsHexDigit))
                .Select(dir => Path.Combine(dir, "codex.exe"))
                .Where(File.Exists).OrderByDescending(File.GetLastWriteTimeUtc).Take(1).ToArray();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { versions = []; }
        foreach (var file in versions) yield return file;
        yield return Path.Combine(localData, "Programs", "Codex", "resources", "codex.exe");
        yield return Path.Combine(localData, "Programs", "OpenAI", "Codex", "resources", "codex.exe");
    }
}
