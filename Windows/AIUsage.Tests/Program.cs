using AIUsage.Desktop;
using System.Diagnostics;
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
    alert.Crossed(new(90, now)) && !alert.Crossed(new(95, now)) && alert.Crossed(new(100, now)) && alert.Crossed(new(100, now.AddDays(1))), "Threshold crossings per window");
var high = new Threshold();
Check(high.Crossed(new(95, now)) && !high.Crossed(new(95, now)) &&
    !high.Crossed(new(95, now.AddSeconds(1))) && !high.Crossed(new(89, now)) && !high.Crossed(new(95, now)) &&
    high.Crossed(new(85, now.AddDays(1))) && !high.Crossed(new(85, now.AddDays(1))),
    "Already above threshold at first observation and reset");
Check(!high.Crossed(new(10, now.AddDays(2)), [80], out var limitRestored) && limitRestored &&
    !high.Crossed(new(85, now.AddDays(2)), [90], out _), "Restoration and disabled thresholds");
var pace = new Forecast();
var end = now.AddHours(3);
Check(pace.Left(new(70, end), now) == null && pace.Left(new(80, end), now.AddMinutes(10)) == TimeSpan.FromMinutes(20)
    && pace.Left(new(90, end.AddHours(1)), now.AddMinutes(20)) == null, "Forecast warmup, growth and reset");
var history = new NotificationHistory();
Check(!history.RemindSoon("a", end, now) && history.RemindSoon("a", end, end.AddMinutes(-5)) &&
    !history.RemindSoon("a", end.AddSeconds(1), end.AddMinutes(-3)) && !history.RemindSoon("b", end, end)
    && history.RemindSoon("a", end.AddDays(1), end.AddDays(1).AddMinutes(-1)), "One reminder per live window");
var badToast = Options.Parse("""{"Seconds":60,"Days":7,"ToastPlace":-1,"ToastSeconds":2147483647,"ToastScreen":"bad","Volume":101,"ForecastMinutes":-1}""");
Check(badToast is { ToastPlace: null, ToastSeconds: null, ToastScreen: null, Volume: null, ForecastMinutes: null },
    "Invalid notification settings fall back to defaults");
var goodToast = Options.Parse("""{"Seconds":60,"Days":7,"ToastPlace":0,"ToastSeconds":15,"ToastScreen":"*","Volume":0,"ForecastMinutes":0}""");
Check(goodToast is { ToastPlace: 0, ToastSeconds: 15, ToastScreen: "*", Volume: 0, ForecastMinutes: 0 },
    "Explicit zero settings and all monitors survive parsing");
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

var claudePathRoot = Directory.CreateTempSubdirectory();
try
{
    var environment = new Dictionary<string, string?>
    {
        ["HOME"] = claudePathRoot.FullName,
        ["CLAUDE_CONFIG_DIR"] = "profile"
    };
    Check(ClaudePaths.HomeDirectory(environment) == Path.GetFullPath(claudePathRoot.FullName) &&
        ClaudePaths.ConfigDirectory(environment: environment) ==
        Path.GetFullPath(Path.Combine(claudePathRoot.FullName, "profile")),
        "Claude paths honor HOME and CLAUDE_CONFIG_DIR overrides");
    environment["CLAUDE_CONFIG_DIR"] = "~/nested";
    Check(ClaudePaths.ConfigDirectory(environment: environment) ==
        Path.GetFullPath(Path.Combine(claudePathRoot.FullName, "nested")),
        "Claude config expands a home-relative override");
}
finally { claudePathRoot.Delete(true); }

var claudeFiveReset = now.AddSeconds(900);
var claudeWeekReset = now.AddDays(7);
var claudeCache = ClaudeStatuslineCache.Parse(Json($$"""
    {
      "model": {"display_name": "Claude Sonnet 4.5"},
      "rate_limits": {
        "five_hour": {"used_percentage": 61, "resets_at": {{claudeFiveReset.ToUnixTimeSeconds()}}},
        "seven_day": {"used_percent": 43.5, "resets_at": {{claudeWeekReset.ToUnixTimeMilliseconds()}}},
        "spend_limit": {"used_usd": 120, "limit_usd": 200,
                        "resets_at": {{claudeWeekReset.ToUnixTimeSeconds()}}, "period": "monthly"}
      }
    }
    """), now);
Check(claudeCache.ModelName == "Claude Sonnet 4.5" &&
    claudeCache.RateLimits?.FiveHour == new ClaudeRateWindow(61, claudeFiveReset) &&
    claudeCache.RateLimits?.SevenDay == new ClaudeRateWindow(43.5, claudeWeekReset) &&
    claudeCache.RateLimits?.Spend is { } derivedSpend &&
    Math.Abs(derivedSpend.UsedPercent - 60) < .001 &&
    derivedSpend.ResetsAt == claudeWeekReset && derivedSpend.UsedUsd == 120 &&
    derivedSpend.LimitUsd == 200 && derivedSpend.Period == "monthly",
    "Claude status line cache parses windows, spend and epoch units");
var altClaudeCache = ClaudeStatuslineCache.Parse(Json("""
    {"rate_limits":{
      "five_hour":{"used_percentage":12,"resets_at":1800003600000},
      "spend_limit":{"used_percentage":75,"used_usd":10,"limit_usd":100,"period":"daily"}}}
    """), null);
Check(altClaudeCache.CapturedAt == null &&
    altClaudeCache.RateLimits?.FiveHour == new ClaudeRateWindow(12, now.AddHours(1)) &&
    altClaudeCache.RateLimits?.SevenDay == null &&
    altClaudeCache.RateLimits?.Spend == new ClaudeSpendLimit(75, null, 10, 100, "daily"),
    "Claude status line explicit spend percentage and millisecond epoch");
var invalidClaudeCache = ClaudeStatuslineCache.Parse(Json("""
    {"model":{},"rate_limits":{
      "five_hour":{"used_percentage":"50","resets_at":1800003600},
      "seven_day":{"used_percentage":-1,"resets_at":1800604800},
      "spend_limit":{"used_usd":10,"limit_usd":0}}}
    """), now);
Check(invalidClaudeCache.RateLimits is null && invalidClaudeCache.ModelName is null,
    "Claude status line rejects malformed values");
var expiringClaude = new ClaudeLimits(
    new ClaudeRateWindow(55, now),
    new ClaudeRateWindow(40, now.AddSeconds(1)),
    new ClaudeSpendLimit(80, now.AddSeconds(-1), 8, 10, "daily"));
var currentClaude = expiringClaude.Current(now);
Check(currentClaude.FiveHour is null && currentClaude.SevenDay?.UsedPercent == 40 &&
    currentClaude.Spend is null &&
    new ClaudeRateWindow(150, now.AddSeconds(1)).EffectivePercent(now) == 100 &&
    new ClaudeSpendLimit(50, null, null, null, null).Active(now) &&
    new ClaudeLimits().Current(now).Empty,
    "Claude windows expire independently and clamp progress");
var claudeCacheRoot = Directory.CreateTempSubdirectory();
try
{
    var cachePath = Path.Combine(claudeCacheRoot.FullName, "aiusage-statusline.json");
    File.WriteAllText(cachePath, """{"rate_limits":{"five_hour":{"used_percentage":33,"resets_at":1800000900}}}""");
    var fromFile = ClaudeStatuslineCache.Read(cachePath);
    Check(fromFile?.RateLimits?.FiveHour?.UsedPercent == 33 && fromFile.CapturedAt != null,
        "Claude status line cache reads local file");
    File.WriteAllText(cachePath, "{broken");
    Check(ClaudeStatuslineCache.Read(cachePath) is null &&
        ClaudeStatuslineCache.Read(Path.Combine(claudeCacheRoot.FullName, "missing.json")) is null,
        "Claude status line cache ignores missing or invalid files");
    File.WriteAllText(cachePath, "[]");
    Check(ClaudeStatuslineCache.Read(cachePath) is null,
        "Claude status line cache requires a JSON object");
}
finally { claudeCacheRoot.Delete(true); }

var claudeAggregate = ClaudeUsageMath.Aggregate(new[]
{
    new ClaudeUsageRecord("a", now.AddHours(-1), "claude-sonnet-4-5", 10, 20, 30, 40, "s1"),
    new ClaudeUsageRecord("b", now.AddHours(-2), "claude-opus-4-1", 5, 0, 0, 95, "s1"),
    new ClaudeUsageRecord("c", now.AddDays(-3), "claude-sonnet-4-5", 1, 1, 1, 1, "s1"),
    new ClaudeUsageRecord("future", now.AddDays(1), "future", 1000, 0, 0, 0, "s1")
}, now.AddDays(-7), now);
Check(claudeAggregate.Breakdown == new ClaudeBreakdown(16, 21, 31, 136, 3) &&
    claudeAggregate.Breakdown.Total == 204 && claudeAggregate.Breakdown.BilledInput == 37 &&
    claudeAggregate.Models.SequenceEqual([
        new Tokens("claude-sonnet-4-5", 104),
        new Tokens("claude-opus-4-1", 100)
    ]),
    "Claude transcript totals, billed input and model order");
var claudeLocalToday = DateOnly.FromDateTime(now.LocalDateTime);
DateTimeOffset ClaudeLocalNoon(DateOnly date)
{
    var local = date.ToDateTime(new TimeOnly(12, 0));
    return new DateTimeOffset(local, TimeZoneInfo.Local.GetUtcOffset(local));
}
var claudeDaily = ClaudeUsageMath.Daily(new[]
{
    new ClaudeUsageRecord("today", ClaudeLocalNoon(claudeLocalToday), "m", 10, 0, 0, 0, "s"),
    new ClaudeUsageRecord("yesterday", ClaudeLocalNoon(claudeLocalToday.AddDays(-1)), "m", 20, 0, 0, 0, "s"),
    new ClaudeUsageRecord("six", ClaudeLocalNoon(claudeLocalToday.AddDays(-6)), "m", 30, 0, 0, 0, "s"),
    new ClaudeUsageRecord("seven", ClaudeLocalNoon(claudeLocalToday.AddDays(-7)), "m", 40, 0, 0, 0, "s"),
    new ClaudeUsageRecord("future", ClaudeLocalNoon(claudeLocalToday.AddDays(1)), "m", 50, 0, 0, 0, "s")
}, ClaudeLocalNoon(claudeLocalToday).AddHours(3), 7);
Check(claudeDaily.Length == 7 &&
    claudeDaily[0].Date == claudeLocalToday.AddDays(-6) && claudeDaily[0].Tokens == 30 &&
    claudeDaily[5].Tokens == 20 &&
    claudeDaily[6] == new ActivityDay(claudeLocalToday, 10) &&
    claudeDaily.Sum(day => day.Tokens) == 60,
    "Claude daily activity windows use local dates");

var claudeRoot = Directory.CreateTempSubdirectory();
try
{
    var claudeConfig = claudeRoot.CreateSubdirectory(".claude");
    var projectA = claudeConfig.CreateSubdirectory("projects").CreateSubdirectory("project-a");
    var transcript = Path.Combine(projectA.FullName, "session-1.jsonl");
    var t1 = now.AddMinutes(-5);
    var t2 = now.AddMinutes(-4);
    var t3 = now.AddMinutes(-3);
    string Stamp(DateTimeOffset value) => value.UtcDateTime.ToString("O");
    string AssistantRow(string? id = null, string model = "claude-sonnet-4-5",
        long input = 0, long output = 0, long cacheWrite = 0, long cacheRead = 0,
        string? timestamp = null, string? requestId = null, string? requestIdKey = "request_id",
        bool apiError = false, bool messageApiError = false, string? padding = null)
    {
        var message = new Dictionary<string, object?>
        {
            ["model"] = model,
            ["usage"] = new Dictionary<string, long>
            {
                ["input_tokens"] = input,
                ["cache_creation_input_tokens"] = cacheWrite,
                ["cache_read_input_tokens"] = cacheRead,
                ["output_tokens"] = output
            }
        };
        if (id != null) message["id"] = id;
        if (messageApiError) message["isApiErrorMessage"] = true;
        var row = new Dictionary<string, object?>
        {
            ["type"] = "assistant",
            ["timestamp"] = timestamp ?? Stamp(t1),
            ["message"] = message,
            ["sessionId"] = "session-1"
        };
        if (requestId != null) row[requestIdKey ?? "request_id"] = requestId;
        if (apiError) row["isApiErrorMessage"] = true;
        if (padding != null) row["padding"] = padding;
        return JsonSerializer.Serialize(row);
    }
    var partialRow = AssistantRow(id: "msg_partial", input: 7, output: 8, timestamp: Stamp(t3));
    var initialRows = new[]
    {
        JsonSerializer.Serialize(new Dictionary<string, object?>
        {
            ["type"] = "user",
            ["role"] = "assistant",
            ["timestamp"] = Stamp(t1),
            ["message"] = new Dictionary<string, object?>
            {
                ["usage"] = new Dictionary<string, long> { ["input_tokens"] = 999 }
            }
        }),
        AssistantRow(id: "msg_1", input: 10, cacheWrite: 20, cacheRead: 30, output: 40, timestamp: Stamp(t1)),
        AssistantRow(id: "msg_2", model: "claude-opus-4-1", input: 5, output: 60, timestamp: Stamp(t2)),
        AssistantRow(id: "msg_synthetic", model: "<synthetic>", input: 1, output: 1, timestamp: Stamp(t1)),
        AssistantRow(id: "msg_api_error", input: 1, output: 1, timestamp: Stamp(t1), apiError: true),
        AssistantRow(id: "msg_message_error", input: 1, output: 1, timestamp: Stamp(t1), messageApiError: true),
        AssistantRow(id: "msg_zero", timestamp: Stamp(t1)),
        AssistantRow(id: "msg_bad_time", input: 1, output: 1, timestamp: "not-a-date"),
        AssistantRow(requestId: "req_fallback", model: "", input: 1, output: 2, timestamp: Stamp(t2)),
        AssistantRow(id: "msg_big", input: 3, output: 4, timestamp: Stamp(t2), padding: new string('x', 70000)),
        """{"type":"assistant","message":{"usage":"""
    };
    File.WriteAllText(transcript, string.Join("\n", initialRows) + "\n" +
        partialRow[..(partialRow.Length / 2)]);
    var claudeSessions = new ClaudeSessions(claudeConfig.FullName, claudeRoot.FullName);
    ClaudeReadResult ReadClaude() => claudeSessions.Read(default);
    var firstClaude = ReadClaude();
    Check(firstClaude.Records.Length == 4 &&
        firstClaude.Records.Select(record => record.Key).SequenceEqual([
            "m:msg_1", "m:msg_2", "m:msg_big", "r:req_fallback"
        ]) &&
        firstClaude.Records[0] == new ClaudeUsageRecord("m:msg_1", t1, "claude-sonnet-4-5", 10, 20, 30, 40, "session-1") &&
        firstClaude.Records[1] == new ClaudeUsageRecord("m:msg_2", t2, "claude-opus-4-1", 5, 0, 0, 60, "session-1") &&
        firstClaude.Records[2].Total == 7 &&
        firstClaude.Records[3] == new ClaudeUsageRecord("r:req_fallback", t2, "unknown", 1, 0, 0, 2, "session-1") &&
        firstClaude.Statusline is null && firstClaude.Email == "",
        "Claude transcript reader filters rows, resumes large lines and keeps partials pending");
    Check(firstClaude.Since(t2).SequenceEqual(firstClaude.Records.Where(record => record.Timestamp >= t2)) &&
        !firstClaude.Since(t3.AddDays(1)).Any(), "Claude window includes tied timestamps and excludes old records");
    firstClaude.Records[0] = firstClaude.Records[1];
    Check(ReadClaude().Records[0].Key == "m:msg_1", "Claude cache is isolated from callers");
    File.AppendAllText(transcript, partialRow[(partialRow.Length / 2)..] + "\n");
    var resumedClaude = ReadClaude();
    Check(resumedClaude.Records.Length == 5 &&
        resumedClaude.Records.Single(record => record.Key == "m:msg_partial").Total == 15,
        "Claude transcript resumes a partial line once");
    Check(ReadClaude().Records.Count(record => record.Key == "m:msg_partial") == 1 &&
        ReadClaude().Records.Length == 5,
        "Claude transcript repeated reads are idempotent");
    File.AppendAllText(transcript, AssistantRow(id: "msg_1", input: 10, cacheWrite: 20,
        cacheRead: 30, output: 50, timestamp: Stamp(t1)) + "\n");
    var higherClaude = ReadClaude();
    Check(higherClaude.Records.Length == 5 &&
        higherClaude.Records.Single(record => record.Key == "m:msg_1").Total == 110,
        "Claude transcript keeps the higher-output duplicate");
    File.AppendAllText(transcript, AssistantRow(id: "msg_1", input: 10, cacheWrite: 20,
        cacheRead: 30, output: 20, timestamp: Stamp(t1)) + "\n");
    Check(ReadClaude().Records.Single(record => record.Key == "m:msg_1").Total == 110,
        "Claude transcript ignores a lower-output duplicate");

    var projectB = claudeConfig.CreateSubdirectory("projects").CreateSubdirectory("project-b");
    var secondTranscript = Path.Combine(projectB.FullName, "session-2.jsonl");
    File.WriteAllText(secondTranscript,
        AssistantRow(id: "msg_1", input: 10, cacheWrite: 20, cacheRead: 30, output: 70, timestamp: Stamp(t1)) + "\n" +
        AssistantRow(id: "msg_file2", input: 2, output: 2, timestamp: Stamp(t2)) + "\n");
    var accountPath = Path.Combine(claudeRoot.FullName, ".claude.json");
    File.WriteAllText(accountPath, """{"oauthAccount":{"emailAddress":"claude@example.com"}}""");
    var statuslineCachePath = Path.Combine(claudeConfig.FullName, "aiusage-statusline.json");
    File.WriteAllText(statuslineCachePath,
        """{"rate_limits":{"five_hour":{"used_percentage":33,"resets_at":""" +
        claudeFiveReset.ToUnixTimeSeconds() + "}}}");
    var mergedClaude = ReadClaude();
    Check(mergedClaude.Records.Length == 6 &&
        mergedClaude.Records.Single(record => record.Key == "m:msg_1").Total == 130 &&
        mergedClaude.Records.Single(record => record.Key == "m:msg_file2").Total == 4 &&
        mergedClaude.Email == "claude@example.com" &&
        mergedClaude.Statusline?.RateLimits?.FiveHour?.UsedPercent == 33 &&
        mergedClaude.Statusline?.CapturedAt != null,
        "Claude reader merges projects, reads account email and status line cache");
    File.WriteAllText(accountPath, """{"oauthAccount":{"emailAddress":"changed@example.com"}}""");
    Check(ReadClaude().Email == "changed@example.com", "Claude account cache tracks changes");
    File.Delete(accountPath);
    File.WriteAllText(Path.Combine(claudeConfig.FullName, ".claude.json"),
        """{"oauthAccount":{"emailAddress":"config@example.com"}}""");
    Check(ReadClaude().Email == "config@example.com",
        "Claude reader falls back to config-directory email");
    File.Delete(secondTranscript);
    var deletedClaude = ReadClaude();
    Check(deletedClaude.Records.Length == 5 &&
        deletedClaude.Records.Single(record => record.Key == "m:msg_1").Total == 110,
        "Claude reader drops removed transcripts");
    File.WriteAllText(transcript,
        AssistantRow(id: "msg_rewritten", input: 4, output: 5, timestamp: Stamp(t3)) + "\n");
    var rewrittenClaude = ReadClaude();
    Check(rewrittenClaude.Records.Length == 1 &&
        rewrittenClaude.Records.Single(record => record.Key == "m:msg_rewritten").Total == 9,
        "Claude reader resets truncated transcripts");
    File.Delete(transcript);
    Check(ReadClaude().Records.Length == 0, "Claude reader handles deleted transcripts");
}
finally { claudeRoot.Delete(true); }

var claudeSetupRoot = Directory.CreateTempSubdirectory();
try
{
    var freshConfig = claudeSetupRoot.CreateSubdirectory("fresh");
    var fresh = new ClaudeStatusline(freshConfig.FullName, claudeSetupRoot.FullName);
    var initialStatusline = fresh.ReadState();
    Check(!initialStatusline.Installed && !initialStatusline.HasExistingStatusLine &&
        !initialStatusline.HasPreviousCommand && initialStatusline.CacheUpdatedAt == null &&
        !File.Exists(fresh.SettingsPath),
        "Claude status line starts disabled");

    var quotedConfig = claudeSetupRoot.CreateSubdirectory("Claude's config");
    var setup = new ClaudeStatusline(quotedConfig.FullName, claudeSetupRoot.FullName);
    var enabled = setup.Enable();
    Check(enabled.Success && enabled.Error is null && enabled.State.Installed &&
        !enabled.State.HasExistingStatusLine && !enabled.State.HasPreviousCommand,
        "Claude status line enables on an empty config");
    using (var document = JsonDocument.Parse(File.ReadAllText(setup.SettingsPath)))
    {
        var statusLine = document.RootElement.GetProperty("statusLine");
        Check(statusLine.GetProperty("type").GetString() == "command" &&
            statusLine.GetProperty("command").GetString() == setup.CommandString &&
            setup.CommandString.StartsWith("powershell -NoProfile -ExecutionPolicy Bypass -File \"") &&
            setup.CommandString.Contains("\"" + setup.ScriptPath.Replace('\\', '/') + "\""),
            "Claude status line writes the PowerShell bridge command");
    }
    var scriptBytes = File.ReadAllBytes(setup.ScriptPath);
    var script = File.ReadAllText(setup.ScriptPath);
    Check(scriptBytes.Length > 3 && scriptBytes[0] == 0xEF && scriptBytes[1] == 0xBB && scriptBytes[2] == 0xBF &&
        script.Contains("Managed by AI Usage") &&
        script.Contains(setup.CachePath.Replace("'", "''")) &&
        script.Contains(setup.PreviousPath.Replace("'", "''")) &&
        script.Contains("cmd.exe") && script.Contains("OpenStandardInput"),
        "Claude bridge script caches stdin and chains previous commands with a UTF-8 BOM");
    if (!OperatingSystem.IsWindows())
        Check(File.GetUnixFileMode(setup.ScriptPath) ==
            (UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute),
            "Claude bridge script is private and executable");
    File.WriteAllText(setup.CachePath, "{}");
    File.WriteAllText(setup.CachePath + ".tmp.99", "partial");
    var cachedStatusline = setup.ReadState();
    Check(cachedStatusline.Installed && cachedStatusline.CacheUpdatedAt != null &&
        !cachedStatusline.HasExistingStatusLine,
        "Claude status line reports cache capture time");
    var disabled = setup.Disable();
    Check(disabled.Success && disabled.Error is null && !disabled.State.Installed &&
        !disabled.State.HasExistingStatusLine && !disabled.State.HasPreviousCommand &&
        disabled.State.CacheUpdatedAt == null,
        "Claude status line disables and cleans up");
    using (var document = JsonDocument.Parse(File.ReadAllText(setup.SettingsPath)))
        Check(!document.RootElement.TryGetProperty("statusLine", out _),
            "Claude status line disable removes a managed-only status line");
    Check(!File.Exists(setup.ScriptPath) && !File.Exists(setup.PreviousPath) &&
        !File.Exists(setup.CachePath) && !File.Exists(setup.CachePath + ".tmp.99"),
        "Claude status line disable deletes bridge files and temp cache");
    var reenabled = setup.Enable();
    var reenabledAgain = setup.Enable();
    Check(reenabled.Success && reenabledAgain.Success && reenabledAgain.State.Installed &&
        !File.Exists(setup.PreviousPath) && !reenabledAgain.State.HasPreviousCommand,
        "Claude status line enable is idempotent");

    var preservedConfig = claudeSetupRoot.CreateSubdirectory("preserved");
    var preserved = new ClaudeStatusline(preservedConfig.FullName, claudeSetupRoot.FullName);
    const string preservedSettings = """
        {
          "permissions": {"allow": ["Bash(ls)"]},
          "customFlag": true,
          "statusLine": {"type": "command", "command": "echo custom aiusage-statusline.ps1", "padding": 2}
        }
        """;
    File.WriteAllText(preserved.SettingsPath, preservedSettings);
    if (!OperatingSystem.IsWindows())
        File.SetUnixFileMode(preserved.SettingsPath, UnixFileMode.UserRead | UnixFileMode.UserWrite);
    var preservedEnable = preserved.Enable();
    Check(preservedEnable.Success && preservedEnable.State.Installed &&
        preservedEnable.State.HasPreviousCommand && !preservedEnable.State.HasExistingStatusLine &&
        File.ReadAllText(preserved.PreviousPath) == "echo custom aiusage-statusline.ps1",
        "Claude status line preserves the previous command");
    using (var document = JsonDocument.Parse(File.ReadAllText(preserved.SettingsPath)))
    {
        var root = document.RootElement;
        var statusLine = root.GetProperty("statusLine");
        Check(root.GetProperty("permissions").GetProperty("allow")[0].GetString() == "Bash(ls)" &&
            root.GetProperty("customFlag").GetBoolean() &&
            statusLine.GetProperty("padding").GetInt32() == 2 &&
            statusLine.GetProperty("type").GetString() == "command" &&
            statusLine.GetProperty("command").GetString() == preserved.CommandString,
            "Claude status line edit preserves settings keys and status line options");
    }
    if (!OperatingSystem.IsWindows())
        Check(File.GetUnixFileMode(preserved.SettingsPath) ==
            (UnixFileMode.UserRead | UnixFileMode.UserWrite) &&
            File.GetUnixFileMode(preserved.PreviousPath) ==
            (UnixFileMode.UserRead | UnixFileMode.UserWrite),
            "Claude status line preserves settings permissions and stores previous command privately");
    var preservedAgain = preserved.Enable();
    Check(preservedAgain.Success && File.ReadAllText(preserved.PreviousPath) == "echo custom aiusage-statusline.ps1",
        "Claude status line re-enable keeps the original previous command");
    var preservedDisable = preserved.Disable();
    using (var document = JsonDocument.Parse(File.ReadAllText(preserved.SettingsPath)))
    {
        var root = document.RootElement;
        var statusLine = root.GetProperty("statusLine");
        Check(preservedDisable.Success && !preservedDisable.State.Installed &&
            preservedDisable.State.HasExistingStatusLine && !preservedDisable.State.HasPreviousCommand &&
            statusLine.GetProperty("command").GetString() == "echo custom aiusage-statusline.ps1" &&
            statusLine.GetProperty("padding").GetInt32() == 2 &&
            root.GetProperty("permissions").GetProperty("allow")[0].GetString() == "Bash(ls)" &&
            root.GetProperty("customFlag").GetBoolean() &&
            !File.Exists(preserved.ScriptPath) && !File.Exists(preserved.PreviousPath),
            "Claude status line disable restores the previous command and keeps settings");
    }
    if (!OperatingSystem.IsWindows())
        Check(File.GetUnixFileMode(preserved.SettingsPath) ==
            (UnixFileMode.UserRead | UnixFileMode.UserWrite),
            "Claude status line disable preserves settings permissions");

    var invalidConfig = claudeSetupRoot.CreateSubdirectory("invalid");
    var invalid = new ClaudeStatusline(invalidConfig.FullName, claudeSetupRoot.FullName);
    File.WriteAllText(invalid.SettingsPath, "{broken");
    var invalidState = invalid.ReadState();
    var invalidEnable = invalid.Enable();
    var invalidDisable = invalid.Disable();
    Check(!invalidState.Installed && !invalidState.HasExistingStatusLine &&
        !invalidEnable.Success && invalidEnable.Error == ClaudeSetupError.InvalidSettings &&
        !invalidDisable.Success && invalidDisable.Error == ClaudeSetupError.InvalidSettings &&
        File.ReadAllText(invalid.SettingsPath) == "{broken" &&
        !File.Exists(invalid.ScriptPath) && !File.Exists(invalid.PreviousPath),
        "Claude status line reports invalid settings without modifying them");
    var arrayConfig = claudeSetupRoot.CreateSubdirectory("array");
    var arraySetup = new ClaudeStatusline(arrayConfig.FullName, claudeSetupRoot.FullName);
    File.WriteAllText(arraySetup.SettingsPath, "[]");
    Check(arraySetup.Enable() is { Success: false, Error: ClaudeSetupError.InvalidSettings } &&
        File.ReadAllText(arraySetup.SettingsPath) == "[]",
        "Claude status line rejects non-object settings");
    var unsupportedConfig = claudeSetupRoot.CreateSubdirectory("unsupported");
    var unsupported = new ClaudeStatusline(unsupportedConfig.FullName, claudeSetupRoot.FullName);
    var unsupportedCases = new[]
    {
        """{"statusLine":"echo hi"}""",
        """{"statusLine":{"type":"static","command":"echo hi"}}""",
        """{"statusLine":{"type":"command","command":42}}"""
    };
    for (int index = 0; index < unsupportedCases.Length; index++)
    {
        File.WriteAllText(unsupported.SettingsPath, unsupportedCases[index]);
        Check(unsupported.Enable() is { Success: false, Error: ClaudeSetupError.UnsupportedStatusLine } &&
            File.ReadAllText(unsupported.SettingsPath) == unsupportedCases[index] &&
            !File.Exists(unsupported.PreviousPath) && !File.Exists(unsupported.ScriptPath),
            $"Claude status line rejects unsupported format {index + 1}");
    }
    var unmanagedConfig = claudeSetupRoot.CreateSubdirectory("unmanaged");
    var unmanaged = new ClaudeStatusline(unmanagedConfig.FullName, claudeSetupRoot.FullName);
    File.WriteAllText(unmanaged.SettingsPath,
        """{"x":1,"statusLine":{"type":"command","command":"echo keep"}}""");
    File.WriteAllText(unmanaged.ScriptPath, "stale");
    var unmanagedDisable = unmanaged.Disable();
    using (var document = JsonDocument.Parse(File.ReadAllText(unmanaged.SettingsPath)))
        Check(unmanagedDisable.Success && !unmanagedDisable.State.Installed &&
            unmanagedDisable.State.HasExistingStatusLine &&
            document.RootElement.GetProperty("statusLine").GetProperty("command").GetString() == "echo keep" &&
            document.RootElement.GetProperty("x").GetInt32() == 1 && !File.Exists(unmanaged.ScriptPath),
            "Claude status line disable leaves unmanaged commands intact");
    var nullConfig = claudeSetupRoot.CreateSubdirectory("null-statusline");
    var nullSetup = new ClaudeStatusline(nullConfig.FullName, claudeSetupRoot.FullName);
    File.WriteAllText(nullSetup.SettingsPath, """{"statusLine":null,"keep":"yes"}""");
    var nullEnable = nullSetup.Enable();
    var nullDisable = nullSetup.Disable();
    using (var document = JsonDocument.Parse(File.ReadAllText(nullSetup.SettingsPath)))
        Check(nullEnable.Success && nullDisable.Success &&
            document.RootElement.GetProperty("keep").GetString() == "yes" &&
            !document.RootElement.TryGetProperty("statusLine", out _),
            "Claude status line replaces and cleans up a null status line");
    if (OperatingSystem.IsWindows())
    {
        var runtimeConfig = claudeSetupRoot.CreateSubdirectory("runtime");
        var runtime = new ClaudeStatusline(runtimeConfig.FullName, claudeSetupRoot.FullName);
        Check(runtime.Enable().Success, "Claude bridge runtime setup");
        static (int ExitCode, string Output, string Error) RunBridge(string command, string input)
        {
            const string executable = "powershell.exe";
            const string commandName = "powershell ";
            if (!command.StartsWith(commandName, StringComparison.Ordinal))
                throw new Exception("Unexpected Claude bridge command");
            var info = new ProcessStartInfo(executable, command[commandName.Length..])
            {
                UseShellExecute = false,
                RedirectStandardInput = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            };
            using var process = Process.Start(info)!;
            process.StandardInput.Write(input);
            process.StandardInput.Close();
            var output = process.StandardOutput.ReadToEnd();
            var error = process.StandardError.ReadToEnd();
            if (!process.WaitForExit(15000))
            {
                try { process.Kill(); } catch { }
                throw new Exception("Claude bridge script timed out");
            }
            return (process.ExitCode, output, error);
        }
        var payload = """{"rate_limits":{"five_hour":{"used_percentage":12,"resets_at":1800000900}}}""";
        var direct = RunBridge(runtime.CommandString, payload);
        Check(direct.ExitCode == 0 && File.ReadAllText(runtime.CachePath) == payload,
            "Claude bridge script caches status line stdin");
        File.WriteAllText(runtime.PreviousPath, "findstr \".\"");
        var chainedPayload = "{\"model\":{\"display_name\":\"Claude\"}}\n";
        var chained = RunBridge(runtime.CommandString, chainedPayload);
        Check(chained.ExitCode == 0 && File.ReadAllText(runtime.CachePath) == chainedPayload &&
            chained.Output.Contains("\"display_name\""),
            $"Claude bridge script chains the previous command (exit {chained.ExitCode}, " +
            $"output '{chained.Output}', error '{chained.Error}')");
    }
}
finally { claudeSetupRoot.Delete(true); }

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
