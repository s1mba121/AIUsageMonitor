using AIUsage.Core;
using System.Text.Json;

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
    alert.Crossed(new(100, now)) && !alert.Crossed(new(100, now.AddDays(1))), "Threshold crossings per window");
Check(TaskbarLayout.Place(1200, 180, 10, [new(0, 200), new(430, 800), new(1060, 1200)]) == 810, "Next to centered application buttons");
Check(TaskbarLayout.Place(800, 200, 10, [new(0, 430), new(410, 600), new(750, 800)]) == null, "No overlap when crowded");
Check(TaskbarLayout.Place(800, 200, 10, []) == null, "Unknown shell layout fails closed");
Check(TaskbarLayout.Place(1200, 44, 5, [], trayStart: 990) == 941, "Missing automation data uses tray edge");
Check(TaskbarLayout.Place(1200, 44, 5, [new(400, 900)], trayStart: 990) == 905, "Fits compact gap");
Check(TaskbarLayout.Place(1200, 44, 5, [new(0, 980)], trayStart: 990) == null, "Protect tray");
Check(TaskbarLayout.Place(1200, 44, 5, [new(0, 1200)], 100, 990) == 941, "Manual override");
Check(TaskbarLayout.Place(1200, 44, 5, [], 0, 990) == 5, "Manual left edge");
Check(TaskbarLayout.Place(1800, 66, 8, [new(600, 1350)], trayStart: 1500) == 1358, "150 percent DPI");
Check(TaskbarLayout.VerticalPosition(1032, 1082, 0, 1080, 26) == 1043, "Taskbar border extends below desktop");
Check(TaskbarLayout.VerticalPosition(-2, 48, 0, 1080, 26) == 11, "Top edge extends beyond desktop");
Check(TaskbarLayout.VerticalPosition(1078, 1126, 0, 1080, 26) == null, "Auto-hidden taskbar");
Check(TaskbarLayout.VerticalPosition(-60, 2, -1440, 0, 33) == -47, "Scaled taskbar on negative coordinates");
Check(TaskbarLayout.Place(1920, 44, 5, [new(791, 1137)], trayStart: 1600) == 1142 &&
    TaskbarLayout.VerticalPosition(1032, 1080, 0, 1080, 26) == 1043, "1920x1080 demo taskbar location");
var fallback = new TaskbarFallback();
fallback.Observe(false, true);
fallback.Observe(false, true);
Check(!fallback.Active, "Allow Explorer to complete a transient redraw");
fallback.Observe(true, true);
fallback.Observe(false, true);
Check(!fallback.Active, "A successful hit test clears prior misses");
fallback.Observe(false, true);
fallback.Observe(false, true);
Check(fallback.Active, "Switch to an independent overlay after persistent occlusion");
fallback.Observe(true, false);
Check(fallback.Active, "Keep working overlay without oscillating");
fallback.Reset();
Check(!fallback.Active, "Retry embedding after Explorer restarts");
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
    var live = await CodexClient.LiveAsync(default);
    Check(live?.Primary?.Used == 29, "Codex app-server handshake and unrelated notifications");
}
finally { Environment.SetEnvironmentVariable("CODEX_USAGE_CODEX_BIN", old); }

using var client = new HttpClient(new CursorFixture());
var api = new CursorClient(client);
Check((await api.ReadAsync(null, 7, default)).Status == Status.Disconnected, "Cursor offline without token");
var cursor = await api.ReadAsync("fixture", 7, default);
Check(cursor.Limits.Primary?.Used == 38 && cursor.Totals?.Requests == 9 && cursor.Totals.Count == 55,
    "Cursor period fallback, totals and request count");
Console.WriteLine($"{tests} checks passed");

sealed class CursorFixture : HttpMessageHandler
{
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken token)
    {
        if (request.RequestUri?.Host != "api2.cursor.sh" || request.Headers.Authorization?.Parameter != "fixture")
            throw new Exception("Unexpected destination or authorization");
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
