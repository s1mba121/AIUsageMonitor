import Foundation

// Retain incomplete lines until the next read of an append-only session log.
actor CodexSessionReader {
    private struct FileState {
        var inode: UInt64
        var reader = JSONLReader()
        var records: [CodexUsageRecord] = []
        var history = SessionHistory()
        var lastLimits: CodexRateLimits?
        var lastLimitsAt: Date?
    }

    private let home: String

    init(home: String = FileManager.default.homeDirectoryForCurrentUser.path) {
        self.home = home
    }
    private var cutoff = Date.distantPast
    private var cachedData: CodexLocalData?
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

    func read(now: Date = Date()) -> CodexLocalData {
        let boundary = SessionHistory.cutoff(at: now)
        let advance = boundary > cutoff
        if boundary != cutoff {
            if boundary < cutoff { files.removeAll() }
            cachedData = nil
            cutoff = boundary
        }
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

        for key in files.keys where fileURLs[key] == nil {
            cachedData = nil
            files.removeValue(forKey: key)
        }

        for (path, url) in fileURLs {
            guard let attrs = try? fm.attributesOfItem(atPath: path),
                  let inode = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value,
                  let size = (attrs[.size] as? NSNumber)?.uint64Value else { continue }

            var state = files[path] ?? FileState(inode: inode)
            if state.inode != inode || size < state.reader.offset {
                cachedData = nil
                state = FileState(inode: inode)
            }

            if advance && !state.records.isEmpty {
                let active = state.records
                state.records = []
                for record in active { retain(record, in: &state) }
            }
            if size > state.reader.offset {
                cachedData = nil
                var reader = state.reader
                do {
                    try reader.read(from: url) { line, _ in
                        processLine(line, into: &state)
                    }
                } catch {
                    // Resume at the last processed chunk on the next refresh.
                }
                state.reader = reader
            }
            files[path] = state
        }

        if let cachedData { return cachedData }
        var records: [CodexUsageRecord] = []
        var history = SessionHistory()
        var latestLimits: CodexRateLimits?
        var latestLimitsAt: Date?
        for state in files.values {
            history.merge(state.history)
            records.append(contentsOf: state.records)
            if let at = state.lastLimitsAt, let limits = state.lastLimits {
                if latestLimitsAt == nil || at > latestLimitsAt! {
                    latestLimitsAt = at
                    latestLimits = limits
                }
            }
        }
        records.sort { $0.timestamp < $1.timestamp }
        let result = CodexLocalData(
            records: records,
            latestRateLimits: latestLimits,
            latestRateLimitsAt: latestLimitsAt,
            history: history
        )
        cachedData = result
        return result
    }

    private func retain(_ record: CodexUsageRecord, in state: inout FileState) {
        if record.timestamp < cutoff {
            state.history.add(day: Calendar.current.startOfDay(for: record.timestamp),
                              tokens: record.total, session: record.sessionID)
        } else {
            state.records.append(record)
        }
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
            retain(record, in: &state)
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
        guard let (primary, secondary) = CodexRateWindow.windows(in: raw) else { return nil }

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

    private static func int64(_ value: Any?) -> Int64 {
        (value as? NSNumber)?.int64Value ?? 0
    }

    private static func parseISO(_ value: String) -> Date? {
        if let date = isoFraction.date(from: value) { return date }
        return isoPlain.date(from: value)
    }
}
