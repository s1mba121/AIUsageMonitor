using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;

namespace AIUsage.Core;

public sealed class CursorClient(HttpClient client)
{
    public async Task<Usage> ReadAsync(string? token, int days, CancellationToken cancel)
    {
        if (string.IsNullOrWhiteSpace(token)) return Usage.Missing(Status.Disconnected);
        async Task<JsonElement> Post(string method, object? body = null)
        {
            using var request = new HttpRequestMessage(HttpMethod.Post,
                "https://api2.cursor.sh/aiserver.v1.DashboardService/" + method);
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token.Trim());
            request.Headers.Add("Connect-Protocol-Version", "1");
            request.Content = JsonContent.Create(body ?? new { });
            using var response = await client.SendAsync(request, cancel);
            if (!response.IsSuccessStatusCode) return default;
            return await response.Content.ReadFromJsonAsync<JsonElement>(cancel);
        }

        async Task<JsonElement> Optional(string method, object? body = null)
        {
            try { return await Post(method, body); }
            catch (Exception e) when (e is HttpRequestException or JsonException or TaskCanceledException)
            { return default; }
        }

        var sand = Optional("GetSandUsageStatus");
        var period = Optional("GetCurrentPeriodUsage");
        var limits = Parse.Cursor(await sand, await period);
        if (limits.Empty) return Usage.Missing(Status.Failed);
        var now = DateTimeOffset.UtcNow;
        long startDate = now.AddDays(-days).ToUnixTimeMilliseconds(), endDate = now.ToUnixTimeMilliseconds();
        var agg = Optional("GetAggregatedUsageEvents", new { teamId = 0, startDate, endDate });
        var count = Optional("GetFilteredUsageEvents", new { teamId = 0, startDate, endDate, page = 1, pageSize = 1 });
        var data = await agg;
        var requests = (await count).Count("totalUsageEventsCount");
        return new(limits, data.ValueKind == JsonValueKind.Object ? Parse.Aggregate(data, requests) : null, Status.Live, now);
    }
}
