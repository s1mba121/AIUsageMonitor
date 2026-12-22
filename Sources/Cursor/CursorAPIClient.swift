import Foundation

enum CursorAPIError: LocalizedError {
    case unauthorized
    case http(Int, String)
    case badResponse

    var isUnauthorized: Bool {
        if case .unauthorized = self { return true }
        return false
    }

    var errorDescription: String? {
        switch self {
        case .unauthorized:
            return "Войдите в Cursor заново и повторите попытку."
        case .http(let code, let body):
            return "Cursor API вернул HTTP \(code): \(body.prefix(180))"
        case .badResponse:
            return "Неожиданный ответ Cursor API."
        }
    }
}

struct CursorAPIClient {
    let token: String
    private let baseURL = URL(string: "https://api2.cursor.sh/aiserver.v1.DashboardService/")!

    func postJSON(_ method: String, body: [String: Any] = [:]) async throws -> [String: Any] {
        var request = URLRequest(url: baseURL.appendingPathComponent(method))
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw CursorAPIError.badResponse
        }
        if http.statusCode == 401 {
            throw CursorAPIError.unauthorized
        }
        guard (200..<300).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw CursorAPIError.http(http.statusCode, text)
        }
        guard !data.isEmpty else { return [:] }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CursorAPIError.badResponse
        }
        return object
    }

    func fetchSnapshot(email: String) async throws -> CursorSnapshot {
        let now = Date()

        async let periodTask = postJSON("GetCurrentPeriodUsage")
        async let planTask = try? postJSON("GetPlanInfo")
        var sand: [String: Any] = [:]
        do {
            sand = try await postJSON("GetSandUsageStatus")
        } catch CursorAPIError.unauthorized {
            throw CursorAPIError.unauthorized
        } catch {
            sand = [:]
        }
        let period = try await periodTask
        let plan = await planTask ?? [:]

        let periodStart = Self.date(fromMillis: period.string("billingCycleStart"))
            ?? Self.isoDate(sand.string("currentPeriodStart"))
            ?? now.addingTimeInterval(-7 * 24 * 3600)
        let grokPercent = sand.double("usagePercent")
        let percent = grokPercent ?? period.dictionary("planUsage")?.double("totalPercentUsed")
        let resetAt = grokPercent != nil
            ? Self.isoDate(sand.string("nextResetTimestampUtc"))
            : Self.date(fromMillis: period.string("billingCycleEnd"))

        let planName = sand.string("cursorPlanName")
            ?? plan.dictionary("planInfo")?.string("planName")
            ?? "Cursor"

        let weeklyEnd = min(resetAt ?? now, now)
        let weeklyStart = min(periodStart, weeklyEnd)
        let monthlyStart = now.addingTimeInterval(-30 * 24 * 3600)

        async let weeklyAggTask = try? postJSON(
            "GetAggregatedUsageEvents",
            body: ["teamId": 0, "startDate": Self.millis(weeklyStart), "endDate": Self.millis(weeklyEnd)]
        )
        async let weeklyCountTask = try? postJSON(
            "GetFilteredUsageEvents",
            body: [
                "teamId": 0,
                "startDate": Self.millis(weeklyStart),
                "endDate": Self.millis(weeklyEnd),
                "page": 1,
                "pageSize": 1,
            ]
        )
        async let monthlyAggTask = try? postJSON(
            "GetAggregatedUsageEvents",
            body: ["teamId": 0, "startDate": Self.millis(monthlyStart), "endDate": Self.millis(now)]
        )
        async let monthlyCountTask = try? postJSON(
            "GetFilteredUsageEvents",
            body: [
                "teamId": 0,
                "startDate": Self.millis(monthlyStart),
                "endDate": Self.millis(now),
                "page": 1,
                "pageSize": 1,
            ]
        )

        var weekly = Self.parseAggregated(await weeklyAggTask ?? [:])
        weekly.requests = (await weeklyCountTask ?? [:]).int("totalUsageEventsCount") ?? 0

        var monthly = Self.parseAggregated(await monthlyAggTask ?? [:])
        monthly.requests = (await monthlyCountTask ?? [:]).int("totalUsageEventsCount") ?? 0

        let prepaid = Double(sand.string("prepaidAvailableCents") ?? "") ?? 0
        let onDemand = Double(
            sand.dictionary("additionalUsageLimit")?.string("spentCents") ?? ""
        ) ?? 0

        return CursorSnapshot(
            percent: percent,
            periodStart: periodStart,
            resetAt: resetAt,
            planName: planName,
            email: email,
            weekly: weekly,
            monthly: monthly,
            prepaidCents: prepaid,
            onDemandSpentCents: onDemand,
            hasAvailableUsage: grokPercent == nil || (sand.bool("hasAvailableUsage") ?? true),
            updatedAt: now,
            isGrokPool: grokPercent != nil
        )
    }

    // MARK: - Parsing

    private static func parseAggregated(_ object: [String: Any]) -> CursorPeriodUsage {
        var totals = CursorTokenTotals()
        var byModel: [String: CursorTokenTotals] = [:]

        for entry in object.array("aggregations") {
            let name = entry.string("modelIntent") ?? "unknown"
            var item = CursorTokenTotals()
            item.input = entry.int64("inputTokens") ?? 0
            item.output = entry.int64("outputTokens") ?? 0
            item.cacheRead = entry.int64("cacheReadTokens") ?? 0
            item.costCents = entry.double("totalCents") ?? 0
            totals.add(item)
            byModel[name, default: CursorTokenTotals()].add(item)
        }

        if let input = object.int64("totalInputTokens") { totals.input = input }
        if let output = object.int64("totalOutputTokens") { totals.output = output }
        if let cache = object.int64("totalCacheReadTokens") { totals.cacheRead = cache }
        if let cost = object.double("totalCostCents") { totals.costCents = cost }

        let models = byModel.compactMap { name, totals -> CursorModelUsage? in
            guard totals.total > 0 else { return nil }
            return CursorModelUsage(name: name, tokens: totals.total, costCents: totals.costCents)
        }.sorted {
            if $0.tokens == $1.tokens { return $0.costCents > $1.costCents }
            return $0.tokens > $1.tokens
        }

        return CursorPeriodUsage(totals: totals, models: models, requests: 0)
    }

    private static func millis(_ date: Date) -> Int64 {
        Int64(date.timeIntervalSince1970 * 1000)
    }

    private static func date(fromMillis value: String?) -> Date? {
        guard let value, let ms = Double(value) else { return nil }
        return Date(timeIntervalSince1970: ms / 1000)
    }

    private static func isoDate(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: value) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: value)
    }
}

// MARK: - JSON helpers

extension Dictionary where Key == String, Value == Any {
    func string(_ key: String) -> String? {
        if let value = self[key] as? String { return value }
        if let value = self[key] as? NSNumber { return value.stringValue }
        return nil
    }

    func double(_ key: String) -> Double? {
        if let value = self[key] as? NSNumber { return value.doubleValue }
        if let value = self[key] as? String { return Double(value) }
        return nil
    }

    func int(_ key: String) -> Int? {
        if let value = self[key] as? NSNumber { return value.intValue }
        if let value = self[key] as? String { return Int(value) }
        return nil
    }

    func int64(_ key: String) -> Int64? {
        if let value = self[key] as? NSNumber { return value.int64Value }
        if let value = self[key] as? String { return Int64(value) }
        return nil
    }

    func bool(_ key: String) -> Bool? {
        if let value = self[key] as? Bool { return value }
        if let value = self[key] as? NSNumber { return value.boolValue }
        return nil
    }

    func dictionary(_ key: String) -> [String: Any]? {
        self[key] as? [String: Any]
    }

    func array(_ key: String) -> [[String: Any]] {
        self[key] as? [[String: Any]] ?? []
    }
}
