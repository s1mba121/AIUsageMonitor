using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace AIUsage.Core;

public enum ClaudeSetupError { InvalidSettings, UnsupportedStatusLine, FileSystem }

public sealed record ClaudeStatuslineState(
    bool Installed,
    bool HasExistingStatusLine,
    bool HasPreviousCommand,
    DateTimeOffset? CacheUpdatedAt);

public sealed record ClaudeStatuslineAction(bool Success, ClaudeSetupError? Error, ClaudeStatuslineState State);

public sealed class ClaudeStatusline
{
    private sealed class SetupException(ClaudeSetupError error) : Exception
    {
        public ClaudeSetupError Error { get; } = error;
    }

    public string ConfigDirectory { get; }
    public string HomeDirectory { get; }
    public string SettingsPath => Path.Combine(ConfigDirectory, "settings.json");
    public string ScriptPath => Path.Combine(ConfigDirectory, "aiusage-statusline.ps1");
    public string PreviousPath => Path.Combine(ConfigDirectory, "aiusage-statusline-previous");
    public string CachePath => Path.Combine(ConfigDirectory, "aiusage-statusline.json");
    public string CommandString => "powershell -NoProfile -ExecutionPolicy Bypass -File \"" +
        ScriptPath.Replace('\\', '/') + "\"";

    public ClaudeStatusline()
        : this(ClaudePaths.ConfigDirectory(), ClaudePaths.HomeDirectory())
    {
    }

    public ClaudeStatusline(string configDirectory, string homeDirectory)
    {
        ConfigDirectory = configDirectory;
        HomeDirectory = homeDirectory;
    }

    public ClaudeStatuslineState ReadState()
    {
        string? command = null;
        try
        {
            if (File.Exists(SettingsPath) && LoadSettings() is { } root &&
                root.TryGetPropertyValue("statusLine", out var raw) && !IsNull(raw) &&
                raw is JsonObject statusLine &&
                statusLine.TryGetPropertyValue("command", out var node) && TryString(node, out var text))
                command = text;
        }
        catch (SetupException)
        {
        }
        catch (Exception ex) when (IsFileError(ex))
        {
        }

        bool installed = command != null && IsOurCommand(command);
        bool existing = command != null && command.Length > 0 && !installed;
        DateTimeOffset? updated = null;
        try
        {
            if (File.Exists(CachePath)) updated = new DateTimeOffset(File.GetLastWriteTimeUtc(CachePath));
        }
        catch (Exception ex) when (IsFileError(ex))
        {
        }
        return new ClaudeStatuslineState(installed, existing, HasPreviousCommand(), updated);
    }

    public ClaudeStatuslineAction Enable()
    {
        try
        {
            PerformEnable();
            return new ClaudeStatuslineAction(true, null, ReadState());
        }
        catch (SetupException ex)
        {
            return new ClaudeStatuslineAction(false, ex.Error, ReadState());
        }
        catch (Exception ex) when (IsFileError(ex))
        {
            return new ClaudeStatuslineAction(false, ClaudeSetupError.FileSystem, ReadState());
        }
    }

    public ClaudeStatuslineAction Disable()
    {
        try
        {
            PerformDisable();
            return new ClaudeStatuslineAction(true, null, ReadState());
        }
        catch (SetupException ex)
        {
            return new ClaudeStatuslineAction(false, ex.Error, ReadState());
        }
        catch (Exception ex) when (IsFileError(ex))
        {
            return new ClaudeStatuslineAction(false, ClaudeSetupError.FileSystem, ReadState());
        }
    }

    private void PerformEnable()
    {
        try
        {
            Directory.CreateDirectory(ConfigDirectory);
        }
        catch (Exception ex) when (IsFileError(ex))
        {
            throw new SetupException(ClaudeSetupError.FileSystem);
        }

        var root = LoadSettings();
        JsonObject? existing = null;
        if (root.TryGetPropertyValue("statusLine", out var raw) && !IsNull(raw))
        {
            if (raw is not JsonObject statusLine) throw new SetupException(ClaudeSetupError.UnsupportedStatusLine);
            if (statusLine.TryGetPropertyValue("type", out var type) && !IsNull(type) &&
                (!TryString(type, out var typeText) || typeText != "command"))
                throw new SetupException(ClaudeSetupError.UnsupportedStatusLine);
            if (statusLine.TryGetPropertyValue("command", out var command) && !IsNull(command) &&
                !TryString(command, out _))
                throw new SetupException(ClaudeSetupError.UnsupportedStatusLine);
            existing = statusLine;
        }

        string? existingCommand = null;
        if (existing != null && existing.TryGetPropertyValue("command", out var node) &&
            TryString(node, out var commandText))
            existingCommand = commandText;
        bool ours = existingCommand != null && IsOurCommand(existingCommand);
        if (!string.IsNullOrEmpty(existingCommand) && !ours)
            WritePrivate(PreviousPath, new UTF8Encoding(false).GetBytes(existingCommand), UnixFileMode.UserRead | UnixFileMode.UserWrite);
        else if (!ours)
            TryDelete(PreviousPath);

        WriteScript();
        var ourCommand = CommandString;
        bool unchanged = ours && existingCommand == ourCommand && existing != null &&
            existing.TryGetPropertyValue("type", out var existingType) &&
            TryString(existingType, out var existingTypeText) && existingTypeText == "command";
        if (unchanged) return;

        var next = existing;
        if (next == null)
        {
            next = new JsonObject();
            root["statusLine"] = next;
        }
        next["type"] = "command";
        next["command"] = ourCommand;
        WriteSettings(root);
    }

    private void PerformDisable()
    {
        var root = LoadSettings();
        if (root.TryGetPropertyValue("statusLine", out var raw) && raw is JsonObject statusLine &&
            statusLine.TryGetPropertyValue("command", out var commandNode) &&
            TryString(commandNode, out var command) && command != null && IsOurCommand(command))
        {
            var previous = ReadPreviousCommand();
            if (!string.IsNullOrWhiteSpace(previous))
            {
                statusLine["command"] = previous;
                if (!statusLine.TryGetPropertyValue("type", out var type) || IsNull(type))
                    statusLine["type"] = "command";
                WriteSettings(root);
            }
            else
            {
                root.Remove("statusLine");
                WriteSettings(root);
            }
        }

        try
        {
            foreach (var path in new[] { ScriptPath, PreviousPath, CachePath })
                if (File.Exists(path)) File.Delete(path);
        }
        catch (Exception ex) when (IsFileError(ex))
        {
            throw new SetupException(ClaudeSetupError.FileSystem);
        }

        try
        {
            if (!Directory.Exists(ConfigDirectory)) return;
            foreach (var path in Directory.EnumerateFiles(ConfigDirectory,
                Path.GetFileName(CachePath) + ".tmp.*"))
            {
                try { File.Delete(path); }
                catch (Exception ex) when (IsFileError(ex)) { }
            }
        }
        catch (Exception ex) when (IsFileError(ex))
        {
        }
    }

    private string? ReadPreviousCommand()
    {
        try
        {
            return File.Exists(PreviousPath) ? File.ReadAllText(PreviousPath) : null;
        }
        catch (Exception ex) when (IsFileError(ex))
        {
            return null;
        }
    }

    private bool HasPreviousCommand() => !string.IsNullOrWhiteSpace(ReadPreviousCommand());

    private JsonObject LoadSettings()
    {
        if (!File.Exists(SettingsPath)) return new JsonObject();
        string text;
        try
        {
            using var reader = new StreamReader(SettingsPath, Encoding.UTF8, detectEncodingFromByteOrderMarks: true);
            text = reader.ReadToEnd();
        }
        catch (Exception ex) when (IsFileError(ex))
        {
            throw new SetupException(ClaudeSetupError.FileSystem);
        }
        try
        {
            return JsonNode.Parse(text) as JsonObject
                ?? throw new SetupException(ClaudeSetupError.InvalidSettings);
        }
        catch (JsonException)
        {
            throw new SetupException(ClaudeSetupError.InvalidSettings);
        }
        catch (ArgumentException)
        {
            throw new SetupException(ClaudeSetupError.InvalidSettings);
        }
    }

    private void WriteSettings(JsonObject root)
    {
        try
        {
            Directory.CreateDirectory(ConfigDirectory);
        }
        catch (Exception ex) when (IsFileError(ex))
        {
            throw new SetupException(ClaudeSetupError.FileSystem);
        }
        var mode = ReadMode(SettingsPath);
        var json = root.ToJsonString(new JsonSerializerOptions { WriteIndented = true }) + "\n";
        WriteAtomic(SettingsPath, new UTF8Encoding(false).GetBytes(json), mode);
    }

    private void WriteScript()
    {
        const string template = """
            # Managed by AI Usage. Captures Claude Code status line JSON for local usage display.
            $ErrorActionPreference = 'SilentlyContinue'
            $cache = '__CACHE__'
            $previous = '__PREVIOUS__'
            $inputStream = [Console]::OpenStandardInput()
            $tmp = $cache + '.tmp.' + $PID
            try {
                $output = [System.IO.File]::Open($tmp, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
                try { $inputStream.CopyTo($output) } finally { $output.Dispose() }
                if ([System.IO.File]::Exists($cache)) {
                    try {
                        [System.IO.File]::Replace($tmp, $cache, $null)
                    } catch {
                        [System.IO.File]::Delete($cache)
                        [System.IO.File]::Move($tmp, $cache)
                    }
                } else {
                    [System.IO.File]::Move($tmp, $cache)
                }
            } catch {
                if ([System.IO.File]::Exists($tmp)) {
                    try { [System.IO.File]::Delete($tmp) } catch { }
                }
            }
            try {
                if ([System.IO.File]::Exists($previous) -and [System.IO.File]::Exists($cache)) {
                    $command = [System.IO.File]::ReadAllText($previous).Trim()
                    if ($command.Length -gt 0) {
                        $interpreter = $env:ComSpec
                        if ([string]::IsNullOrWhiteSpace($interpreter)) { $interpreter = 'cmd.exe' }
                        $psi = New-Object System.Diagnostics.ProcessStartInfo
                        $psi.FileName = $interpreter
                        $psi.Arguments = '/d /s /c "' + $command + ' < "' + $cache + '""'
                        $psi.UseShellExecute = $false
                        $psi.CreateNoWindow = $true
                        $psi.RedirectStandardOutput = $true
                        $psi.RedirectStandardError = $true
                        $process = [System.Diagnostics.Process]::Start($psi)
                        if ($process -ne $null) {
                            $outTask = $process.StandardOutput.ReadToEndAsync()
                            $errTask = $process.StandardError.ReadToEndAsync()
                            $process.WaitForExit()
                            $outText = $outTask.GetAwaiter().GetResult()
                            $errText = $errTask.GetAwaiter().GetResult()
                            if ($outText.Length -gt 0) { [Console]::Out.Write($outText) }
                            if ($errText.Length -gt 0) { [Console]::Error.Write($errText) }
                        }
                    }
                }
            } catch { }
            exit 0
            """;
        var script = template
            .Replace("__CACHE__", QuotePowerShell(CachePath), StringComparison.Ordinal)
            .Replace("__PREVIOUS__", QuotePowerShell(PreviousPath), StringComparison.Ordinal);
        var encoding = new UTF8Encoding(encoderShouldEmitUTF8Identifier: true);
        var preamble = encoding.GetPreamble();
        var body = encoding.GetBytes(script);
        var bytes = new byte[preamble.Length + body.Length];
        preamble.CopyTo(bytes, 0);
        body.CopyTo(bytes, preamble.Length);
        WritePrivate(ScriptPath, bytes,
            UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
    }

    private void WritePrivate(string path, byte[] data, UnixFileMode mode)
    {
        try
        {
            Directory.CreateDirectory(ConfigDirectory);
            WriteAtomic(path, data, mode);
        }
        catch (Exception ex) when (IsFileError(ex))
        {
            throw new SetupException(ClaudeSetupError.FileSystem);
        }
    }

    private static void WriteAtomic(string path, byte[] data, UnixFileMode? mode)
    {
        var directory = Path.GetDirectoryName(path);
        if (!string.IsNullOrEmpty(directory)) Directory.CreateDirectory(directory);
        var temporary = path + ".tmp." + Guid.NewGuid().ToString("N");
        try
        {
            using (var stream = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            {
                stream.Write(data, 0, data.Length);
                stream.Flush(true);
            }
            File.Move(temporary, path, true);
        }
        catch
        {
            try { if (File.Exists(temporary)) File.Delete(temporary); }
            catch (Exception ex) when (IsFileError(ex)) { }
            throw;
        }
        ApplyMode(path, mode);
    }

    private static UnixFileMode? ReadMode(string path)
    {
        if (OperatingSystem.IsWindows() || !File.Exists(path)) return null;
        try { return File.GetUnixFileMode(path); }
        catch (Exception ex) when (IsFileError(ex) || ex is PlatformNotSupportedException) { return null; }
    }

    private static void ApplyMode(string path, UnixFileMode? mode)
    {
        if (mode is not UnixFileMode value || OperatingSystem.IsWindows()) return;
        try { File.SetUnixFileMode(path, value); }
        catch (Exception ex) when (IsFileError(ex) || ex is PlatformNotSupportedException) { }
    }

    private void TryDelete(string path)
    {
        try
        {
            if (File.Exists(path)) File.Delete(path);
        }
        catch (Exception ex) when (IsFileError(ex))
        {
        }
    }

    private static bool IsNull(JsonNode? node) =>
        node is null || node.GetValueKind() == JsonValueKind.Null;

    private static bool TryString(JsonNode? node, out string? value)
    {
        value = null;
        if (node is JsonValue json && json.TryGetValue<string>(out var text))
        {
            value = text;
            return true;
        }
        return false;
    }

    private bool IsOurCommand(string command) =>
        string.Equals(command, CommandString, StringComparison.Ordinal) ||
        command.Contains(ScriptPath, StringComparison.OrdinalIgnoreCase) ||
        command.Contains(Path.GetFileName(ScriptPath), StringComparison.OrdinalIgnoreCase);

    private static string QuotePowerShell(string value) => value.Replace("'", "''", StringComparison.Ordinal);

    private static bool IsFileError(Exception ex) =>
        ex is IOException or UnauthorizedAccessException or NotSupportedException or ArgumentException
            or System.Security.SecurityException;
}
