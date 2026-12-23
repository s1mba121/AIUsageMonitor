using System.Diagnostics;
using System.Text;
using System.Text.Json;

namespace AIUsage.Core;

public static class CodexClient
{
    private static ProcessStartInfo? Locate()
    {
        var directories = (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator);
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var npm = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "npm");
        var paths = directories.Select(x => x.Trim('"')).Where(Path.IsPathFullyQualified)
            .Prepend(Path.Combine(home, ".codex", "bin"))
            .Prepend(Path.Combine(home, ".codex", "packages", "standalone", "current", "bin")).ToArray();
        var exe = paths.Select(dir => Path.Combine(dir, "codex.exe")).FirstOrDefault(File.Exists);
        if (exe is not null) return new(exe);
        var node = paths.Select(dir => Path.Combine(dir, "node.exe")).FirstOrDefault(File.Exists);
        var script = paths.Prepend(npm).Select(dir => Path.Combine(dir, "node_modules", "@openai", "codex", "bin", "codex.js"))
            .FirstOrDefault(File.Exists);
        return node is null || script is null ? null : new(node) { ArgumentList = { script } };
    }

    public static async Task<(Limits? Limits, bool Desktop)> LiveAsync(CancellationToken cancel,
        IEnumerable<string> desktopExecutables)
    {
        var path = Environment.GetEnvironmentVariable("CODEX_USAGE_CODEX_BIN");
        if (!string.IsNullOrWhiteSpace(path) && Path.IsPathFullyQualified(path) && File.Exists(path))
            return (await Query(new(path), cancel), false);

        foreach (var file in desktopExecutables)
        {
            cancel.ThrowIfCancellationRequested();
            if (!Path.IsPathFullyQualified(file) || !File.Exists(file)) continue;
            try
            {
                return (await Query(new(file), cancel), true);
            }
            catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or UnauthorizedAccessException)
            {
                // Some Store packages allow discovery but prevent direct execution.
            }
        }

        var info = Locate();
        if (info == null) return (null, false);
        return (await Query(info, cancel), false);
    }

    private static async Task<Limits> Query(ProcessStartInfo info, CancellationToken cancel)
    {
        info.ArgumentList.Add("app-server");
        info.UseShellExecute = false;
        info.CreateNoWindow = true;
        info.RedirectStandardInput = info.RedirectStandardOutput = info.RedirectStandardError = true;
        info.StandardInputEncoding = new UTF8Encoding(false);
        info.StandardOutputEncoding = Encoding.UTF8;
        info.Environment.Remove("CURSOR_USAGE_TOKEN");
        using var process = Process.Start(info) ?? throw new IOException();
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancel);
        timeout.CancelAfter(TimeSpan.FromSeconds(15));
        var ct = timeout.Token;
        process.ErrorDataReceived += (_, _) => { };
        process.BeginErrorReadLine();
        async Task Send(object msg) => await process.StandardInput.WriteLineAsync(JsonSerializer.Serialize(msg).AsMemory(), ct);
        async Task<JsonElement> Request(int id, string method, object args)
        {
            await Send(new { jsonrpc = "2.0", id, method, @params = args });
            while (await process.StandardOutput.ReadLineAsync(ct) is string line)
            {
                using var result = JsonDocument.Parse(line);
                var root = result.RootElement;
                if (root.Count("id") != id) continue;
                if (!root.TryGetProperty("result", out var response)) throw new IOException("Codex RPC failed");
                return response.Clone();
            }
            throw new EndOfStreamException();
        }
        try
        {
            await Request(1, "initialize", new { clientInfo = new { name = "ai-usage", version = typeof(CodexClient).Assembly.GetName().Version!.ToString(3) } });
            await Send(new { jsonrpc = "2.0", method = "initialized", @params = new { } });
            return Parse.Codex(await Request(2, "account/rateLimits/read", new { excludeResetCreditDetails = true }));
        }
        finally
        {
            process.StandardInput.Close();
            if (!process.WaitForExit(500))
                try { process.Kill(entireProcessTree: true); }
                catch (InvalidOperationException) { }
        }
    }
}
