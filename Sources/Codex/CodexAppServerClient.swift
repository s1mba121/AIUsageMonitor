import Foundation

struct LiveCodexData {
    let rateLimits: CodexRateLimits
    let usage: CodexAccountUsage?
}

enum CodexAppServerError: LocalizedError {
    case binaryNotFound
    case launchFailed(String)
    case notRunning
    case timeout
    case processExited
    case noData
    case rpc(String)

    var isTimeout: Bool {
        if case .timeout = self { return true }
        return false
    }

    var errorDescription: String? {
        switch self {
        case .binaryNotFound:
            return localized("codex.notFound")
        case .launchFailed(let message):
            return localized("codex.launchError", message)
        case .notRunning:
            return localized("codex.stopped")
        case .timeout:
            return localized("codex.timeout")
        case .processExited:
            return localized("codex.exited")
        case .noData:
            return localized("codex.empty")
        case .rpc(let message):
            return message.isEmpty ? localized("codex.apiError") : message
        }
    }
}

final class CodexAppServerClient: @unchecked Sendable {
    private struct Pending {
        let continuation: CheckedContinuation<[String: Any], Error>
        let timeout: DispatchWorkItem
    }

    private let binaries: () -> [URL]

    init(binaries: @escaping () -> [URL] = CodexExecutable.installed) {
        self.binaries = binaries
    }

    private let lock = NSLock()
    private var process: Process?
    private var stdinHandle: FileHandle?
    private var stdoutHandle: FileHandle?
    private var readBuffer = Data()
    private var nextID = 1
    private var pending: [Int: Pending] = [:]
    private var isInitialized = false

    func fetchLive() async throws -> LiveCodexData {
        try await ensureStarted()
        do {
            let rateResult = try await request(
                "account/rateLimits/read",
                params: ["excludeResetCreditDetails": true],
                timeout: 10
            )
            guard let limits = Self.parseRateLimits(rateResult) else { throw CodexAppServerError.noData }
            var usage: CodexAccountUsage?
            if let usageResult = try? await request("account/usage/read", params: [:], timeout: 10) {
                usage = Self.parseUsage(usageResult)
            }
            return LiveCodexData(rateLimits: limits, usage: usage)
        } catch {
            if let appError = error as? CodexAppServerError, appError.isTimeout {
                stop()
            }
            throw error
        }
    }

    func stop() {
        let snapshot: (Process?, [Pending]) = withLock {
            let proc = process
            isInitialized = false
            stdoutHandle?.readabilityHandler = nil
            stdoutHandle = nil
            stdinHandle = nil
            process = nil
            readBuffer.removeAll()
            let waiters = Array(pending.values)
            pending.removeAll()
            return (proc, waiters)
        }
        for waiter in snapshot.1 {
            waiter.timeout.cancel()
            waiter.continuation.resume(throwing: CodexAppServerError.processExited)
        }
        if let proc = snapshot.0, proc.isRunning {
            proc.terminate()
        }
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func ensureStarted() async throws {
        if withLock({ isInitialized && process?.isRunning == true }) { return }
        stop()

        // Only retry startup. A provider error after initialization belongs to
        // the selected account and must not silently switch to another client.
        var lastError: Error = CodexAppServerError.binaryNotFound
        for binary in binaries() {
            do {
                try start(binary)
                _ = try await request(
                    "initialize",
                    params: ["clientInfo": [
                        "name": "codex-usage",
                        "title": "AI Usage",
                        "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
                    ]],
                    timeout: 8
                )
                try send(["jsonrpc": "2.0", "method": "initialized", "params": [:] as [String: Any]])
                withLock { isInitialized = true }
                return
            } catch {
                stop()
                lastError = error
            }
        }
        throw lastError
    }

    private func start(_ binary: URL) throws {
        let proc = Process()
        proc.environment = ProcessInfo.processInfo.environment.filter { $0.key != "CURSOR_USAGE_TOKEN" }
        proc.executableURL = binary
        proc.arguments = ["app-server", "--listen", "stdio://"]
        let inPipe = Pipe()
        let outPipe = Pipe()
        // The helper may exit between isRunning and a write during startup.
        _ = fcntl(inPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice
        proc.terminationHandler = { [weak self] finished in
            self?.handleTermination(of: finished)
        }

        do {
            try proc.run()
        } catch {
            throw CodexAppServerError.launchFailed(error.localizedDescription)
        }

        let outHandle = outPipe.fileHandleForReading
        withLock {
            process = proc
            stdinHandle = inPipe.fileHandleForWriting
            stdoutHandle = outHandle
            readBuffer.removeAll()
            isInitialized = false
        }
        guard proc.isRunning else { throw CodexAppServerError.processExited }
        outHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            self?.ingest(data, from: handle)
        }
    }

    private func handleTermination(of proc: Process) {
        let waiters: [Pending] = withLock {
            guard process === proc else { return [] }
            isInitialized = false
            stdoutHandle?.readabilityHandler = nil
            stdoutHandle = nil
            stdinHandle = nil
            process = nil
            readBuffer.removeAll()
            let all = Array(pending.values)
            pending.removeAll()
            return all
        }
        for waiter in waiters {
            waiter.timeout.cancel()
            waiter.continuation.resume(throwing: CodexAppServerError.processExited)
        }
    }

    private func send(_ object: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: object)
        var line = data
        line.append(0x0A)
        let handle: FileHandle? = withLock { stdinHandle }
        guard let handle else { throw CodexAppServerError.notRunning }
        do {
            try handle.write(contentsOf: line)
        } catch {
            throw CodexAppServerError.launchFailed(error.localizedDescription)
        }
    }

    private func request(
        _ method: String,
        params: [String: Any],
        timeout: TimeInterval
    ) async throws -> [String: Any] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[String: Any], Error>) in
            let id: Int = withLock {
                let value = nextID
                nextID += 1
                return value
            }
            let timeoutWork = DispatchWorkItem { [weak self] in
                guard let self else { return }
                let waiter: Pending? = self.withLock {
                    self.pending.removeValue(forKey: id)
                }
                guard let waiter else { return }
                waiter.continuation.resume(throwing: CodexAppServerError.timeout)
            }
            withLock {
                pending[id] = Pending(continuation: continuation, timeout: timeoutWork)
            }
            DispatchQueue.global(qos: .utility).asyncAfter(
                deadline: .now() + timeout,
                execute: timeoutWork
            )

            let payload: [String: Any] = [
                "jsonrpc": "2.0",
                "id": id,
                "method": method,
                "params": params,
            ]
            do {
                try send(payload)
            } catch {
                let waiter: Pending? = withLock { pending.removeValue(forKey: id) }
                waiter?.timeout.cancel()
                waiter?.continuation.resume(throwing: error)
            }
        }
    }

    private func ingest(_ data: Data, from handle: FileHandle) {
        var lines: [Data] = []
        withLock {
            guard handle === stdoutHandle else { return }
            readBuffer.append(data)
            var start = readBuffer.startIndex
            while let newline = readBuffer[start...].firstIndex(of: 0x0A) {
                if newline > start {
                    lines.append(Data(readBuffer[start..<newline]))
                }
                start = readBuffer.index(after: newline)
            }
            if start > readBuffer.startIndex {
                readBuffer = Data(readBuffer[start...])
            }
        }
        for line in lines {
            handleLine(line)
        }
    }

    private func handleLine(_ line: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let idValue = object["id"] else { return }

        let id: Int
        if let number = idValue as? NSNumber {
            id = number.intValue
        } else if let string = idValue as? String, let number = Int(string) {
            id = number
        } else {
            return
        }

        let waiter: Pending? = withLock { pending.removeValue(forKey: id) }
        guard let waiter else { return }
        waiter.timeout.cancel()

        if let error = object["error"] as? [String: Any] {
            let message = error["message"] as? String ?? ""
            waiter.continuation.resume(throwing: CodexAppServerError.rpc(Self.shortError(message)))
        } else {
            waiter.continuation.resume(returning: object["result"] as? [String: Any] ?? [:])
        }
    }

    private static func shortError(_ message: String) -> String {
        var text = message
        for prefix in [
            "failed to fetch codex rate limits: ",
            "failed to fetch token usage profile: ",
            "failed to fetch usage: ",
        ] {
            if let range = text.range(of: prefix, options: .caseInsensitive) {
                text.removeSubrange(range)
            }
        }
        if let range = text.range(of: "<html", options: .caseInsensitive) {
            text = String(text[..<range.lowerBound])
        }
        if let range = text.range(of: "content-type=", options: .caseInsensitive) {
            text = String(text[..<range.lowerBound])
        }
        if let range = text.range(of: #"^GET https?://\S+ failed: "#, options: .regularExpression) {
            text.removeSubrange(range)
        }
        text = text.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ";:.")))
        if text.count > 160 {
            text = String(text.prefix(160)) + "…"
        }
        return text
    }

    private static func number(_ value: Any?) -> NSNumber? {
        value as? NSNumber
    }

    private static func parseRateLimits(_ root: [String: Any]) -> CodexRateLimits? {
        let byId = root["rateLimitsByLimitId"] as? [String: Any]
        guard let snapshot = (byId?["codex"] as? [String: Any]) ?? (root["rateLimits"] as? [String: Any]),
              let (primary, secondary) = CodexRateWindow.windows(in: snapshot) else { return nil }

        let credits = snapshot["credits"] as? [String: Any]
        let resetInfo = root["rateLimitResetCredits"] as? [String: Any]
        let resetCount = (resetInfo?["availableCount"] as? NSNumber)?.intValue ?? 0
        let balance = (credits?["balance"] as? String)
            ?? (credits?["balance"] as? NSNumber)?.stringValue

        return CodexRateLimits(
            primary: primary,
            secondary: secondary,
            planType: snapshot["planType"] as? String,
            creditsBalance: balance,
            hasCredits: (credits?["hasCredits"] as? Bool) ?? false,
            unlimitedCredits: (credits?["unlimited"] as? Bool) ?? false,
            resetCredits: resetCount,
            limitId: snapshot["limitId"] as? String
        )
    }

    private static func parseUsage(_ root: [String: Any]) -> CodexAccountUsage? {
        guard let summary = root["summary"] as? [String: Any] else { return nil }
        var usage = CodexAccountUsage()
        usage.lifetimeTokens = number(summary["lifetimeTokens"])?.int64Value
        usage.peakDailyTokens = number(summary["peakDailyTokens"])?.int64Value
        usage.currentStreakDays = number(summary["currentStreakDays"])?.intValue
        usage.longestStreakDays = number(summary["longestStreakDays"])?.intValue
        usage.longestRunningTurnSec = number(summary["longestRunningTurnSec"])?.intValue

        if let buckets = root["dailyUsageBuckets"] as? [[String: Any]] {
            var daily: [String: Int64] = [:]
            for bucket in buckets {
                guard let date = bucket["startDate"] as? String,
                      let tokens = number(bucket["tokens"])?.int64Value else { continue }
                daily[date] = max(daily[date] ?? 0, tokens)
            }
            usage.daily = daily
        }
        return usage
    }
}
