using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;

namespace AIUsage.Core;

public sealed class WindowsRelease
{
    private const string Repo = "s1mba121/AIUsageMonitor";
    private const string LegacyPrefix = "windows-v";
    private readonly string digest;
    private readonly long size;
    private readonly string url;
    public Version Version { get; }

    private WindowsRelease(Version version, string tag, string file, string sha, long bytes)
    {
        Version = version;
        url = $"https://github.com/{Repo}/releases/download/{tag}/{file}";
        digest = sha;
        size = bytes;
    }

    public static async Task<WindowsRelease?> CheckAsync(HttpClient client, Version current, string arch, CancellationToken ct)
    {
        if (arch is not ("x64" or "arm64")) throw new ArgumentException(nameof(arch));
        using var request = new HttpRequestMessage(HttpMethod.Get, $"https://api.github.com/repos/{Repo}/releases?per_page=100");
        request.Headers.UserAgent.ParseAdd("AIUsage-Windows/" + current);
        using var response = await client.SendAsync(request, ct);
        response.EnsureSuccessStatusCode();
        var releases = await response.Content.ReadFromJsonAsync<JsonElement>(ct);
        if (releases.ValueKind != JsonValueKind.Array) throw new InvalidDataException();
        WindowsRelease? latest = null;
        foreach (var release in releases.EnumerateArray())
        {
            if (release.Get("draft").ValueKind != JsonValueKind.False ||
                release.Get("prerelease").ValueKind != JsonValueKind.False ||
                release.Text("tag_name") is not string tag) continue;
            var prefix = tag.StartsWith(LegacyPrefix, StringComparison.Ordinal) ? LegacyPrefix : "v";
            if (!tag.StartsWith(prefix, StringComparison.Ordinal) ||
                !Version.TryParse(tag[prefix.Length..], out var version) || version.Build < 0 ||
                version.Revision >= 0 || tag != prefix + version || version <= (latest?.Version ?? current) ||
                release.Get("assets").ValueKind != JsonValueKind.Array) continue;
            var file = $"AI-Usage-{version}-win-{arch}-Setup.exe";
            foreach (var asset in release.Get("assets").EnumerateArray())
            {
                if (asset.Text("name") != file || asset.Count("size") is not long bytes ||
                    bytes is <= 0 or > 300_000_000 || asset.Text("digest") is not string sha ||
                    !sha.StartsWith("sha256:", StringComparison.Ordinal) || sha.Length != 71 ||
                    !sha[7..].All(Uri.IsHexDigit)) continue;
                latest = new(version, tag, file, sha[7..], bytes);
                break;
            }
        }
        return latest;
    }

    public async Task DownloadAsync(HttpClient client, string path, CancellationToken ct)
    {
        using var response = await client.GetAsync(url, HttpCompletionOption.ResponseHeadersRead, ct);
        response.EnsureSuccessStatusCode();
        using var input = await response.Content.ReadAsStreamAsync(ct);
        using var output = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None, 65536, true);
        using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
        byte[] buffer = new byte[65536];
        int read;
        while ((read = await input.ReadAsync(buffer, ct)) > 0)
        {
            if (output.Length + read > size) throw new InvalidDataException();
            hash.AppendData(buffer, 0, read);
            await output.WriteAsync(buffer.AsMemory(0, read), ct);
        }
        if (output.Length != size || !Convert.ToHexString(hash.GetHashAndReset()).Equals(digest, StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException("Installer checksum mismatch");
    }
}
