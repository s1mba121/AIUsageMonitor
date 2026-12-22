import Foundation

/// Читает rollout-сессии Codex из ~/.codex/sessions и ~/.codex/archived_sessions.
/// Файлы только дописываются, поэтому каждый файл разбирается инкрементально:
/// храним смещение, хвост незавершённой строки и уже извлечённые записи.
actor CodexSessionReader {
    private struct FileState {
        var inode: UInt64
        var offset: UInt64 = 0
        var pending = Data()
        var records: [CodexUsageRecord] = []
        var lastLimits: CodexRateLimits?
        var lastLimitsAt: Date?
    }

    private let home = FileManager.default.homeDirectoryForCurrentUser.path
    private var files: [String: FileState] = [:]

    private static let tokenUsageMarker = Data("\"token_usage_record\"".utf8)
    private static let rateLimitsMarker = Data("\"rate_limits\"".utf8)

    private static let isoFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    func read() -> CodexLocalData {
        let fm = FileManager.default
        let roots = ["\(home)/.codex/sessions", "\(home)/.codex/archived_sessions"]
        var fileURLs: [String: URL] = [:]

        for root in roots where fm.fileExists(atPath: root) {
            let rootURL = URL(fileURLWithPath: root)
            guard let enumerator = fm.enumerator(
                at: rootURL,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: []
            ) else { continue }
            for case let url as URL in enumerator {
                guard url.pathExtension == "jsonl" else { continue }
                guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey]),
                      values.isRegularFile == true else { continue }
                fileURLs[url.path] = url
            }
        }

        // Сессии могли удалить или архивировать — убираем их из кэша.
        for key in files.keys where fileURLs[key] == nil {
            files.removeValue(forKey: key)
        }

        for (path, url) in fileURLs {
            guard let attrs = try? fm.attributesOfItem(atPath: path),
                  let inode = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value,
                  let size = (attrs[.size] as? NSNumber)?.uint64Value else { continue }

            var state = files[path] ?? FileState(inode: inode)
            if state.inode != inode || size < state.offset {
                // Файл переписали или заменили.
                state = FileState(inode: inode)
            }

            if size > state.offset {
                if let handle = try? FileHandle(forReadingFrom: url) {
                    do {
                        try handle.seek(toOffset: state.offset)
                        if let chunk = try handle.readToEnd(), !chunk.isEmpty {
                            state.offset += UInt64(chunk.count)
                            process(chunk: chunk, into: &state)
                        }
                    } catch {
                        // Оставляем состояние как есть, попробуем в следующий раз.
                    }
                    try? handle.close()
                }
            }
            files[path] = state
        }

        var records: [CodexUsageRecord] = []
        var latestLimits: CodexRateLimits?
        var latestLimitsAt: Date?
        for state in files.values {
            records.append(contentsOf: state.records)
            if let at = state.lastLimitsAt, let limits = state.lastLimits {
                if latestLimitsAt == nil || at > latestLimitsAt! {
                    latestLimitsAt = at
                    latestLimits = limits
                }
            }
        }
        records.sort { $0.timestamp < $1.timestamp }
        return CodexLocalData(
            records: records,
            latestRateLimits: latestLimits,
            latestRateLimitsAt: latestLimitsAt
        )
    }

    // MARK: - Parsing

    private func process(chunk: Data, into state: inout FileState) {
        var buffer = state.pending
        buffer.append(chunk)

        var lineStart = buffer.startIndex
        var searchStart = buffer.startIndex
        while let newline = buffer[searchStart...].firstIndex(of: 0x0A) {
            if newline > lineStart {
                processLine(buffer[lineStart..<newline], into: &state)
            }
            lineStart = buffer.index(after: newline)
            searchStart = lineStart
        }
        state.pending = lineStart < buffer.endIndex ? Data(buffer[lineStart...]) : Data()
    }

    private func processLine(_ line: Data, into state: inout FileState) {
        let isUsage = line.range(of: Self.tokenUsageMarker) != nil
        let isRate = !isUsage && line.range(of: Self.rateLimitsMarker) != nil
        guard isUsage || isRate else { return }

        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let timestampString = object["timestamp"] as? String,
              let timestamp = Self.parseISO(timestampString) else { return }

        let type = object["type"] as? String
        guard let payload = object["payload"] as? [String: Any] else { return }

        if type == "token_usage_record", isUsage,
           let usage = payload["usage"] as? [String: Any] {
            let input = Self.int64(usage["input_tokens"])
            let cached = Self.int64(usage["cached_input_tokens"])
            let output = Self.int64(usage["output_tokens"])
            let reasoning = Self.int64(usage["reasoning_output_tokens"])
            let reportedTotal = Self.int64(usage["total_tokens"])
            let total = reportedTotal > 0 ? reportedTotal : input + output
            let sessionID = (payload["session_id"] as? String)
                ?? (payload["thread_id"] as? String)
                ?? ""
            let record = CodexUsageRecord(
                timestamp: timestamp,
                model: payload["model"] as? String ?? "unknown",
                input: input,
                cached: cached,
                output: output,
                reasoning: reasoning,
                total: total,
                sessionID: sessionID
            )
            state.records.append(record)
        } else if type == "event_msg",
                  let rawLimits = payload["rate_limits"] as? [String: Any],
                  let limits = Self.parseLimits(rawLimits) {
            if state.lastLimitsAt == nil || timestamp >= state.lastLimitsAt! {
                state.lastLimitsAt = timestamp
                state.lastLimits = limits
            }
        }
    }

    private static func parseLimits(_ raw: [String: Any]) -> CodexRateLimits? {
        let primary = parseWindow(raw["primary"])
        let secondary = parseWindow(raw["secondary"])
        // У бесплатного плана окна пустые — такие снимки пропускаем,
        // чтобы не затирать последний осмысленный лимит.
        guard primary != nil || secondary != nil else { return nil }

        let credits = raw["credits"] as? [String: Any]
        let balanceString = credits?["balance"] as? String
            ?? (credits?["balance"] as? NSNumber)?.stringValue
        return CodexRateLimits(
            primary: primary,
            secondary: secondary,
            planType: raw["plan_type"] as? String ?? raw["planType"] as? String,
            creditsBalance: balanceString,
            hasCredits: (credits?["has_credits"] as? Bool) ?? (credits?["hasCredits"] as? Bool) ?? false,
            unlimitedCredits: (credits?["unlimited"] as? Bool) ?? false,
            resetCredits: 0,
            limitId: raw["limit_id"] as? String
        )
    }

    private static func parseWindow(_ value: Any?) -> CodexRateWindow? {
        guard let dict = value as? [String: Any],
              let resets = (dict["resets_at"] as? NSNumber)?.doubleValue,
              resets > 0 else { return nil }
        let used = (dict["used_percent"] as? NSNumber)?.doubleValue ?? 0
        let minutes = (dict["window_minutes"] as? NSNumber)?.intValue ?? 0
        return CodexRateWindow(
            usedPercent: used,
            windowMinutes: minutes > 0 ? minutes : 300,
            resetsAt: Date(timeIntervalSince1970: resets)
        )
    }

    private static func int64(_ value: Any?) -> Int64 {
        (value as? NSNumber)?.int64Value ?? 0
    }

    private static func parseISO(_ value: String) -> Date? {
        if let date = isoFraction.date(from: value) { return date }
        return isoPlain.date(from: value)
    }
}
