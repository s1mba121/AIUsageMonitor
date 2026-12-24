using AIUsage.Desktop;
using System.Text.Json;
using System.Xml.Linq;

if (args is ["app-server"])
{
    while (Console.ReadLine() is string line)
    {
        var request = JsonSerializer.Deserialize<JsonElement>(line);
        switch (request.GetProperty("method").GetString())
        {
            case "initialize":
                Console.WriteLine("""{"id":1,"result":{}}""");
                break;
            case "account/rateLimits/read":
                Console.WriteLine("""{"method":"ignore"}""");
                Console.WriteLine("""{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":29,"resetsAt":1800000030}}}}""");
                return;
        }
    }
    return;
}

int tests = 0;
void Check(bool ok, string name)
{
    if (!ok) throw new Exception(name);
    Console.WriteLine($"PASS {name}");
    tests++;
}
JsonElement Json(string value) => JsonSerializer.Deserialize<JsonElement>(value);
var now = DateTimeOffset.FromUnixTimeSeconds(1800000000);
var codex = Parse.Codex(Json("""{"rateLimitsByLimitId":{"codex":{"primary":{"usedPercent":0,"resetsAt":1800000030},"secondary":{"usedPercent":"32.4","resetsAt":1800000900},"credits":{"balance":"9.3"}}}}"""));
Check(codex.Primary?.Used == 0 && codex.Weekly?.Used == 32.4 && codex.Credits == "9.3", "Codex live windows");
Check(codex.Current(now.AddSeconds(30)).Primary == null && codex.Current(now.AddSeconds(30)).Weekly != null, "Reset boundary");
Check(new Usage(codex, null, Status.Local, now.AddHours(-2)).Visible(now).Empty, "Stale quota hidden");
Check(Parse.Codex(Json("""{"primary":{"window_minutes":10080,"resets_at":1800000900,"used_percent":55}}""")).Weekly?.Used == 55, "Weekly-only plan");
Check(Parse.Codex(Json("""{"primary":{"resetsAt":1800000030}}""")).Empty, "Missing usage isn't zero");
var period = Json("""{"planUsage":{"totalPercentUsed":37},"billingCycleEnd":"1800000900000"}""");
Check(Parse.Cursor(default, period).Primary == new Limit(37, now.AddSeconds(900)), "Cursor plan fallback");
Check(Parse.Cursor(Json("""{"usagePercent":"63.1"}"""), period).Primary?.Used == 63.1, "Cursor pool precedence");
var aggregate = Parse.Aggregate(Json("""{"aggregations":[{"modelIntent":"a","inputTokens":2,"cacheReadTokens":3},{"modelIntent":"a","outputTokens":6}],"totalCostCents":"75"}"""), 9);
Check(aggregate.Count == 11 && aggregate.Cost == .75 && aggregate.Models.Length == 1, "Model grouping and cost");
var alert = new Threshold();
Check(!alert.Crossed(new(70, now)) && alert.Crossed(new(80, now)) && !alert.Crossed(new(85, now)) &&
    alert.Crossed(new(90, now)) && !alert.Crossed(new(95, now)) && alert.Crossed(new(100, now)) && !alert.Crossed(new(100, now.AddDays(1))), "Threshold crossings per window");
Check(TaskbarLayout.Place(1200, 180, 10, [new(0, 200), new(430, 800), new(1060, 1200)]) == 210, "Leftmost free gap after Windows widgets");
Check(TaskbarLayout.Place(800, 200, 10, [new(0, 430), new(410, 600), new(750, 800)]) == null, "No overlap when crowded");
Check(TaskbarLayout.Place(800, 200, 10, []) == null, "Unknown shell layout fails closed");
Check(TaskbarLayout.Place(1200, 44, 5, [], trayStart: 990) == 5, "Start at left when only tray is known");
Check(TaskbarLayout.Place(1200, 44, 5, [new(400, 900)], trayStart: 990) == 5, "Prefer left edge to gap on right");
Check(TaskbarLayout.Place(1200, 44, 5, [new(0, 980)], trayStart: 990) == null, "Protect tray");
Check(TaskbarLayout.Place(1200, 44, 5, [new(0, 1200)], 100, 990) == 941, "Manual override");
Check(TaskbarLayout.Place(1200, 44, 5, [], 0, 990) == 5, "Manual left edge");
Check(TaskbarLayout.Place(1800, 66, 8, [new(600, 1350)], trayStart: 1500) == 8, "150 percent DPI");
Check(TaskbarLayout.VerticalPosition(1032, 1082, 0, 1080, 26) == 1043, "Taskbar border extends below desktop");
Check(TaskbarLayout.VerticalPosition(-2, 48, 0, 1080, 26) == 11, "Top edge extends beyond desktop");
Check(TaskbarLayout.VerticalPosition(1078, 1126, 0, 1080, 26) == null, "Auto-hidden taskbar");
Check(TaskbarLayout.VerticalPosition(-60, 2, -1440, 0, 33) == -47, "Scaled taskbar on negative coordinates");
Check(TaskbarLayout.Place(1920, 183, 5, [new(791, 1137)], trayStart: 1600) == 5 &&
    TaskbarLayout.VerticalPosition(1032, 1080, 0, 1080, 26) == 1043, "1920x1080 demo taskbar location");
Check(TaskbarLayout.Place(1920, 183, 5, [new(0, 50), new(50, 106), new(120, 330)], trayStart: 1600) == 335,
    "Skip left-aligned Start and system buttons");
Check(TaskbarLayout.Place(1920, 183, 5, [new(0, 100), new(293, 1100)], trayStart: 1600) == 105,
    "Exact fit between left-aligned buttons");
var cursorDemo = new Limits(new(42.6, null));
var codexDemo = new Limits(new(64, null), new(32, null));
Check(TaskbarReadout.Percent(cursorDemo.Primary, "F1", true) == "42,6%" &&
    TaskbarReadout.Percent(cursorDemo.Primary, "F1", false) == "42.6%" &&
    TaskbarReadout.Percent(cursorDemo.Primary, "F1", true, remaining: true) == "57,4%",
    "Percent formatting uses culture and remaining mode");
Check(TaskbarReadout.Percent(codexDemo.Primary, "F0", true) == "64%" &&
    TaskbarReadout.Percent(codexDemo.Weekly, "F0", true, remaining: true) == "68%" &&
    TaskbarReadout.Percent(codexDemo.Primary, "F0", true, remaining: true) == "36%",
    "Codex windows format independently");
Check(TaskbarReadout.Percent(null, "F0", false) == "—" &&
    TaskbarReadout.Percent(new(102, null), "F0", false, remaining: true) == "0%",
    "Unknown and over-limit values in remaining mode");
Check(TaskbarReadout.Percent(new(0, null), "F1", false) == "0.0%", "Zero Cursor usage keeps decimal precision");
var cursorEntry = new TaskbarEntry("cursor", "42.6%", "Cursor 42.6%", 42.6);
var codexEntry = new TaskbarEntry("codex", "64% · 32%", "Codex 5h 64% / week 32%", 64);
var thirdEntry = new TaskbarEntry("third", "17%", "Third 17%", 17);
var both = TaskbarReadout.Create([cursorEntry, codexEntry], false);
Check(both.Entries.Select(x => x.Text).SequenceEqual(["42.6%", "64% · 32%"]) && both.Peak == 64 &&
    !both.Tooltip.Contains("Осталось"), "Generic taskbar readout combines entries");
var remainingReadout = TaskbarReadout.Create([
    new TaskbarEntry("cursor", "57.4%", "Cursor 57.4%", 42.6),
    new TaskbarEntry("codex", "36% · 68%", "Codex 5h 36% / week 68%", 64)
], true, remaining: true);
Check(remainingReadout.Entries[0].Text == "57.4%" && remainingReadout.Entries[1].Text == "36% · 68%" &&
    remainingReadout.Peak == 64 && remainingReadout.Tooltip.Contains("Осталось"),
    "Remaining display preserves usage for warnings");
var missing = TaskbarReadout.Create([
    new TaskbarEntry("cursor", "—", "Cursor —", null),
    new TaskbarEntry("codex", "—", "Codex —", null)
], true);
Check(missing.Entries.Select(x => x.Text).SequenceEqual(["—", "—"]) && missing.Peak == null,
    "Missing values keep selected providers visible");
var third = TaskbarReadout.Create([cursorEntry, codexEntry, thirdEntry], false);
Check(third.Entries.Count == 3 && third.Entries[2].ProviderId == "third" && third.Peak == 64 &&
    third.Tooltip.Contains("Third 17%"), "Arbitrary third provider needs no readout changes");
var justCursor = TaskbarReadout.Create([cursorEntry], false);
Check(justCursor.Entries.Count == 1 && justCursor.Peak == 42.6 && !justCursor.Tooltip.Contains("Codex"),
    "Single visible provider hides others from taskbar");
var justCodex = TaskbarReadout.Create([codexEntry], true);
Check(justCodex.Entries.Count == 1 && justCodex.Peak == 64 && !justCodex.Tooltip.Contains("Cursor"),
    "Codex-only taskbar readout");
var migrated = Options.Parse("""{"Russian":true,"Pin":true,"Seconds":60,"Days":7,"UseOverlay":false,"Floating":true,"Position":18,"Providers":2}""")!;
Check(!migrated.Remaining && migrated.Pin && migrated.Position == 18 && migrated.Russian &&
    migrated.LegacyProviders == null && !migrated.ShowsProvider("cursor") && migrated.ShowsProvider("codex") &&
    migrated.ShowsProvider("third"), "Preserve taskbar settings and open provider selection from Windows 1.3.0");
Check(!JsonSerializer.Serialize(migrated).Contains("Floating") && !JsonSerializer.Serialize(migrated).Contains("UseOverlay") &&
    !JsonSerializer.Serialize(migrated).Contains("\"Providers\""), "Discard obsolete display modes and legacy provider enum");
var legacyCursor = Options.Parse("""{"Russian":false,"Seconds":60,"Days":7,"Pin":true,"Alerts":false,"Providers":1}""")!;
Check(legacyCursor.ShowsProvider("cursor") && !legacyCursor.ShowsProvider("codex") && legacyCursor.ShowsProvider("third"),
    "Legacy Cursor-only taskbar selection");
var legacyBoth = Options.Parse("""{"Russian":false,"Seconds":60,"Days":7,"Pin":true,"Alerts":false,"Providers":0}""")!;
Check(legacyBoth.HiddenProviderIds.Length == 0, "Legacy Both taskbar selection");
var generic = Options.Parse("""{"Russian":false,"Seconds":60,"Days":7,"Pin":true,"Alerts":false,"HiddenProviderIds":["third"]}""")!;
Check(!generic.ShowsProvider("third") && generic.ShowsProvider("cursor") && generic.ShowsProvider("codex") &&
    generic.ShowsProvider("fourth"), "Unknown provider ids persist and new providers default visible");
var toggled = generic.SetProviderVisible("fourth", false).SetProviderVisible("third", true);
Check(toggled.ShowsProvider("third") && !toggled.ShowsProvider("fourth") && toggled.ShowsProvider("cursor"),
    "Provider visibility toggles arbitrary ids");
Check(JsonSerializer.Deserialize<Options>(JsonSerializer.Serialize(toggled)) is { } restored &&
    restored.HiddenProviderIds.SequenceEqual(["fourth"]), "Hidden provider selection round-trips");

var manifestPath = Path.Combine(AppContext.BaseDirectory, "Package.appxmanifest");
Check(File.Exists(manifestPath), "Store manifest is available to tests");
var manifest = XDocument.Load(manifestPath);
XNamespace foundation = "http://schemas.microsoft.com/appx/manifest/foundation/windows10";
XNamespace uap5 = "http://schemas.microsoft.com/appx/manifest/uap/windows10/5";
XNamespace restricted = "http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities";
var identity = manifest.Root!.Element(foundation + "Identity")!;
Check((string?)identity.Attribute("Name") == "s1mba121.AIUsageMonitor" &&
    (string?)identity.Attribute("Publisher") == "CN=71D4C92F-A4FC-4522-A3FF-23EBFBE88DE1" &&
    (string?)identity.Attribute("Version") == typeof(Options).Assembly.GetName().Version!.ToString(4),
    "Store package identity and version");
var properties = manifest.Root.Element(foundation + "Properties")!;
Check((string?)properties.Element(foundation + "PublisherDisplayName") == "s1mba121" &&
    (string?)properties.Element(foundation + "Logo") == @"Assets\StoreLogo.png", "Store publisher and logo");
var target = manifest.Root.Element(foundation + "Dependencies")!.Element(foundation + "TargetDeviceFamily")!;
Check((string?)target.Attribute("Name") == "Windows.Desktop" &&
    (string?)target.Attribute("MinVersion") == "10.0.22000.0", "Windows 11 package target");
var application = manifest.Root.Element(foundation + "Applications")!.Element(foundation + "Application")!;
Check((string?)application.Attribute("Id") == "App" &&
    (string?)application.Attribute("Executable") == "AIUsage.exe" &&
    (string?)application.Attribute("EntryPoint") == "Windows.FullTrustApplication", "Full-trust desktop entry point");
var uap = XNamespace.Get("http://schemas.microsoft.com/appx/manifest/uap/windows10");
var defaultTile = application.Element(uap + "VisualElements")?.Element(uap + "DefaultTile");
Check(defaultTile != null &&
    (string?)defaultTile.Attribute("Wide310x150Logo") == @"Assets\Wide310x150Logo.png" &&
    (string?)defaultTile.Attribute("Square310x310Logo") == @"Assets\Square310x310Logo.png" &&
    !defaultTile.Elements(uap + "ShowOn").Any(), "Store tile artwork is declared correctly");
var startup = application.Element(foundation + "Extensions")!.Element(uap5 + "Extension")!;
var startupTask = startup.Element(uap5 + "StartupTask")!;
Check((string?)startup.Attribute("Category") == "windows.startupTask" &&
    (string?)startup.Attribute("Executable") == "AIUsageStartup.exe" &&
    (string?)startup.Attribute("EntryPoint") == "Windows.FullTrustApplication" &&
    (string?)startupTask.Attribute("TaskId") == "AIUsageStartup" &&
    (string?)startupTask.Attribute("Enabled") == "false", "Background startup task uses the launcher");
Check(manifest.Root.Element(foundation + "Capabilities")!.Elements(restricted + "Capability")
    .Select(item => (string?)item.Attribute("Name")).SequenceEqual(["runFullTrust"]), "No restricted capabilities beyond full trust");
static (int Width, int Height) PngSize(string path)
{
    var bytes = File.ReadAllBytes(path);
    if (bytes.Length < 24 || bytes[0] != 0x89 || bytes[1] != 0x50 || bytes[2] != 0x4E || bytes[3] != 0x47)
        throw new Exception("Not a PNG file: " + path);
    int ReadInt(int offset) => (bytes[offset] << 24) | (bytes[offset + 1] << 16) | (bytes[offset + 2] << 8) | bytes[offset + 3];
    return (ReadInt(16), ReadInt(20));
}
foreach (var (name, width, height) in new[] {
    ("StoreLogo.png", 50, 50), ("StoreLogo.scale-125.png", 63, 63),
    ("StoreLogo.scale-150.png", 75, 75), ("StoreLogo.scale-200.png", 100, 100),
    ("StoreLogo.scale-400.png", 200, 200),
    ("Square44x44Logo.png", 44, 44), ("Square150x150Logo.png", 150, 150),
    ("Wide310x150Logo.png", 310, 150), ("Square310x310Logo.png", 310, 310),
    ("Square44x44Logo.scale-400.png", 176, 176), ("Square150x150Logo.scale-200.png", 300, 300),
    ("Wide310x150Logo.scale-125.png", 388, 188), ("Square310x310Logo.scale-400.png", 1240, 1240) })
{
    var file = Path.Combine(AppContext.BaseDirectory, "Assets", name);
    Check(File.Exists(file) && PngSize(file) == (width, height), "Store asset " + name);
}
foreach (var size in new[] { 16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 80, 96, 256 })
{
    foreach (var form in new[] { "unplated", "lightunplated" })
    {
        var name = $"Square44x44Logo.targetsize-{size}_altform-{form}.png";
        var file = Path.Combine(AppContext.BaseDirectory, "Assets", name);
        Check(File.Exists(file) && PngSize(file) == (size, size), "Store asset " + name);
    }
}
var migrationRoot = Directory.CreateTempSubdirectory();
try
{
    var legacy = migrationRoot.CreateSubdirectory("legacy");
    var targetDir = migrationRoot.CreateSubdirectory("target");
    File.WriteAllText(Path.Combine(legacy.FullName, AppData.SettingsFileName), "legacy-settings");
    File.WriteAllText(Path.Combine(legacy.FullName, AppData.TokenFileName), "legacy-token");
    Check(AppData.MigrateFrom(legacy.FullName, targetDir.FullName) &&
        File.ReadAllText(Path.Combine(targetDir.FullName, AppData.SettingsFileName)) == "legacy-settings" &&
        File.ReadAllText(Path.Combine(targetDir.FullName, AppData.TokenFileName)) == "legacy-token" &&
        File.ReadAllText(Path.Combine(legacy.FullName, AppData.SettingsFileName)) == "legacy-settings" &&
        File.ReadAllText(Path.Combine(legacy.FullName, AppData.TokenFileName)) == "legacy-token",
        "Migrate legacy settings and saved token without removing legacy files");
    File.WriteAllText(Path.Combine(legacy.FullName, AppData.SettingsFileName), "changed");
    File.WriteAllText(Path.Combine(targetDir.FullName, AppData.SettingsFileName), "packaged-settings");
    Check(!AppData.MigrateFrom(legacy.FullName, targetDir.FullName) &&
        File.ReadAllText(Path.Combine(targetDir.FullName, AppData.SettingsFileName)) == "packaged-settings",
        "Migration never overwrites packaged settings");
    var secondLegacy = migrationRoot.CreateSubdirectory("legacy2");
    var secondTarget = migrationRoot.CreateSubdirectory("target2");
    File.WriteAllText(Path.Combine(secondLegacy.FullName, AppData.SettingsFileName), "new-legacy");
    Check(AppData.MigrateFrom(secondLegacy.FullName, secondTarget.FullName) &&
        File.ReadAllText(Path.Combine(secondTarget.FullName, AppData.SettingsFileName)) == "new-legacy",
        "Migration copies missing settings");
    File.Delete(Path.Combine(secondTarget.FullName, AppData.SettingsFileName));
    File.WriteAllText(Path.Combine(secondLegacy.FullName, AppData.SettingsFileName), "newer-legacy");
    Check(!AppData.MigrateFrom(secondLegacy.FullName, secondTarget.FullName) &&
        !File.Exists(Path.Combine(secondTarget.FullName, AppData.SettingsFileName)),
        "Migration only runs once");
    var thirdLegacy = migrationRoot.CreateSubdirectory("legacy3");
    var thirdTarget = migrationRoot.CreateSubdirectory("target3");
    File.WriteAllText(Path.Combine(thirdLegacy.FullName, AppData.SettingsFileName), "legacy-settings");
    File.WriteAllText(Path.Combine(thirdLegacy.FullName, AppData.TokenFileName), "legacy-token");
    File.WriteAllText(Path.Combine(thirdTarget.FullName, AppData.SettingsFileName), "packaged-settings");
    Check(AppData.MigrateFrom(thirdLegacy.FullName, thirdTarget.FullName) &&
        File.ReadAllText(Path.Combine(thirdTarget.FullName, AppData.SettingsFileName)) == "packaged-settings" &&
        File.ReadAllText(Path.Combine(thirdTarget.FullName, AppData.TokenFileName)) == "legacy-token",
        "Migration imports missing files without overwriting packaged data");
    var blockedLegacy = migrationRoot.CreateSubdirectory("legacy4");
    var blockedTarget = Path.Combine(migrationRoot.FullName, "blocked-target");
    File.WriteAllText(Path.Combine(blockedLegacy.FullName, AppData.SettingsFileName), "retry-settings");
    File.WriteAllText(blockedTarget, "not a directory");
    Check(!AppData.MigrateFrom(blockedLegacy.FullName, blockedTarget) &&
        File.ReadAllText(Path.Combine(blockedLegacy.FullName, AppData.SettingsFileName)) == "retry-settings",
        "Migration leaves legacy files intact after a storage failure");
    File.Delete(blockedTarget);
    Check(AppData.MigrateFrom(blockedLegacy.FullName, blockedTarget) &&
        File.ReadAllText(Path.Combine(blockedTarget, AppData.SettingsFileName)) == "retry-settings",
        "Migration succeeds when retried after a storage failure");
}
finally { migrationRoot.Delete(true); }
var home = Directory.CreateTempSubdirectory();
try
{
    var file = Path.Combine(home.CreateSubdirectory("sessions").FullName, "a.jsonl");
    var sessions = new Sessions(home.FullName);
    Usage Read(int days = 7) => sessions.Read(now, days, default);
    File.WriteAllText(file, """
        {"type":"turn_context","payload":{"model":"demo"}}
        {"type":"event_msg","timestamp":"2027-01-15T07:59:00Z","payload":{"type":"token_count","info":{"last_token_usage":{"total_tokens":25}},"rate_limits":{"primary":{"used_percent":41,"resets_at":1800000900}}}}
        {"type":"token_usage_record","timestamp":"2027-01-15T07:59:00Z","payload":{"usage":{"total_tokens":25}}}
        {"type":"token_usage_record","timestamp":"2027-01-05T07:59:00Z","payload":{"usage":{"input_tokens":3,"output_tokens":5}}}
        """ + "\n{");
    File.SetLastWriteTimeUtc(file, now.UtcDateTime);
    Check(Read().Totals?.Count == 25 && Read(30).Totals?.Count == 33 && Read().Limits.Primary?.Used == 41, "Local windows and cached periods");
    var daily = Read().Totals!.Daily;
    Check(daily.Length == 7 && daily.Sum(x => x.Tokens) == 25 &&
        daily.Single(x => x.Tokens == 25).Date == DateOnly.FromDateTime(now.AddMinutes(-1).LocalDateTime) &&
        daily[0].Date == DateOnly.FromDateTime(now.LocalDateTime.AddDays(-6)), "Daily history includes empty local dates");
    Check(Read(30).Totals!.Daily.Sum(x => x.Tokens) == 33, "Thirty-day activity matches the model totals");
    File.AppendAllText(file, "\"type\":\"token_usage_record\",\"timestamp\":\"2027-01-15T07:59:10Z\",\"payload\":{\"usage\":{\"total_tokens\":100}}}\n");
    File.SetLastWriteTimeUtc(file, now.UtcDateTime);
    Check(Read().Totals?.Count == 125 && Read().Totals?.Models.Single().Model == "demo", "Partial line resumed once");
    File.WriteAllText(file, """
        {"type":"event_msg","timestamp":"2027-01-15T07:59:00Z","payload":{"type":"token_count","info":{"last_token_usage":{"total_tokens":18}}}}
        """ + "\n");
    File.SetLastWriteTimeUtc(file, now.UtcDateTime);
    Check(Read().Totals?.Count == 18, "Truncated sessions and legacy token_count");
    File.Delete(file);
    Check(Read().Totals is null, "Deleted sessions removed");
}
finally { home.Delete(true); }
var old = Environment.GetEnvironmentVariable("CODEX_USAGE_CODEX_BIN");
try
{
    Environment.SetEnvironmentVariable("CODEX_USAGE_CODEX_BIN", Environment.ProcessPath);
    var (live, desktop) = await CodexClient.LiveAsync(default, []);
    Check(!desktop && live?.Primary?.Used == 29, "Codex app-server handshake and unrelated notifications");
}
finally { Environment.SetEnvironmentVariable("CODEX_USAGE_CODEX_BIN", old); }
var desktopRoot = Directory.CreateTempSubdirectory();
try
{
    var store = desktopRoot.CreateSubdirectory("store");
    var runtime = desktopRoot.CreateSubdirectory(Path.Combine("OpenAI", "Codex", "bin", "1234abcd"));
    File.WriteAllText(Path.Combine(runtime.FullName, "codex.exe"), "");
    var candidates = CodexDesktop.Executables(desktopRoot.FullName, store.FullName).ToArray();
    Check(candidates.First() == Path.Combine(store.FullName, "app", "resources", "codex.exe"), "Codex Desktop Store path");
    Check(candidates.Contains(Path.Combine(runtime.FullName, "codex.exe")), "Codex Desktop managed runtime");
    Environment.SetEnvironmentVariable("CODEX_USAGE_CODEX_BIN", null);
    var (live, desktop) = await CodexClient.LiveAsync(default, [candidates[0], Environment.ProcessPath!]);
    Check(desktop && live?.Primary?.Used == 29, "Bundled app-server without a separate CLI");
}
finally
{
    Environment.SetEnvironmentVariable("CODEX_USAGE_CODEX_BIN", old);
    desktopRoot.Delete(true);
}

using var client = new HttpClient(new CursorFixture());
var api = new CursorClient(client);
Check((await api.ReadAsync(null, 7, default)).Status == Status.Disconnected, "Cursor offline without token");
var cursor = await api.ReadAsync("fixture", 7, default);
Check(cursor.Limits.Primary?.Used == 38 && cursor.Totals?.Requests == 9 && cursor.Totals.Count == 55,
    "Cursor period fallback, totals and request count");
var liveUsage = new Usage(codex, null, Status.Live, now);
var cached = liveUsage.OnRefresh(Usage.Missing(Status.Failed), now.AddSeconds(5));
Check(cached.Status == Status.Cached && cached.Observed == now, "Network failure preserves the original observation time");
Check(cached.OnRefresh(Usage.Missing(Status.Failed), now.AddHours(1)).Limits.Empty, "Never keep expired limits");
Check(cached.OnRefresh(Usage.Missing(Status.Unauthorized), now).Limits.Empty, "Never keep rejected account data");
using var denied = new HttpClient(new CursorFixture(System.Net.HttpStatusCode.Unauthorized));
Check((await new CursorClient(denied).ReadAsync("fixture", 7, default)).Status == Status.Unauthorized, "Rejected token");
using var offline = new HttpClient(new CursorFixture(System.Net.HttpStatusCode.ServiceUnavailable));
Check((await new CursorClient(offline).ReadAsync("fixture", 7, default)).Status == Status.Failed, "Service unavailable");
await new ReleaseChecks().Run(Check);
Console.WriteLine($"{tests} checks passed");

sealed class CursorFixture(System.Net.HttpStatusCode? failure = null) : HttpMessageHandler
{
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken token)
    {
        if (request.RequestUri?.Host != "api2.cursor.sh" || request.Headers.Authorization?.Parameter != "fixture")
            throw new Exception("Unexpected destination or authorization");
        if (failure.HasValue) return Task.FromResult(new HttpResponseMessage(failure.Value));
        var data = request.RequestUri.Segments.Last() switch
        {
            "GetCurrentPeriodUsage" => """{"planUsage":{"totalPercentUsed":38}}""",
            "GetAggregatedUsageEvents" => """{"totalInputTokens":50,"totalOutputTokens":5}""",
            "GetFilteredUsageEvents" => """{"totalUsageEventsCount":"9"}""",
            _ => null
        };
        return Task.FromResult(data == null ? new HttpResponseMessage(System.Net.HttpStatusCode.NotFound)
            : new HttpResponseMessage { Content = new StringContent(data) });
    }
}
