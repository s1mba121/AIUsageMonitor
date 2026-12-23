using System.Net.Http.Json;
using System.Security.Cryptography;
using AIUsage.Core;

sealed class ReleaseChecks : HttpMessageHandler
{
    private readonly byte[] content = [1, 2, 3];
    private bool corrupt;
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        var url = request.RequestUri!;
        if (url.Host == "github.com")
        {
            if (!url.AbsolutePath.EndsWith("/v1.4.0/AI-Usage-1.4.0-win-arm64-Setup.exe")) throw new Exception();
            return Task.FromResult(new HttpResponseMessage { Content = new ByteArrayContent(corrupt ? [1,2,4] : content) });
        }
        object Entry(string version, string arch = "arm64", bool draft = false, bool prerelease = false, string prefix = "windows-v") =>
            new { tag_name = prefix + version, draft, prerelease, assets = new[] { new {
                name = $"AI-Usage-{version}-win-{arch}-Setup.exe", size = content.Length,
                digest = "sha256:" + Convert.ToHexString(SHA256.HashData(content)) } } };
        return Task.FromResult(new HttpResponseMessage { Content = JsonContent.Create(new[] {
            Entry("9.0.0",draft:true), Entry("8.0.0",prerelease:true), Entry("7.0.0",prefix:"other-v"), Entry("6.0.0", "universal", prefix:"v"),
            Entry("1.4.0",prefix:"v"), Entry("1.5.0","x64"), Entry("1.3.2") }) });
    }

    public async Task Run(Action<bool,string> check)
    {
        using var http = new HttpClient(this);
        var release = await WindowsRelease.CheckAsync(http, new(1,3,0), "arm64", default);
        check(release?.Version == new Version(1,4,0), "Stable Windows release for matching CPU");
        check(await WindowsRelease.CheckAsync(http, new(1,5,0), "x64", default) == null, "Reject same and older versions");
        var legacy = await WindowsRelease.CheckAsync(http, new(1,3,2), "x64", default);
        check(legacy?.Version == new Version(1,5,0), "Legacy Windows tags remain eligible");
        var dir = Directory.CreateTempSubdirectory();
        try
        {
            string path = Path.Combine(dir.FullName, "test.bin");
            await release!.DownloadAsync(http, path, default);
            check(File.ReadAllBytes(path).SequenceEqual(content), "Verified update payload");
            corrupt = true;
            try { await release.DownloadAsync(http, path + ".bad", default); throw new Exception("Corruption accepted"); }
            catch (InvalidDataException) { check(true, "Reject altered update"); }
        }
        finally { dir.Delete(true); }
    }
}
