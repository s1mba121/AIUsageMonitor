import Foundation

// The test executable doubles as a local stdio server. No user account is queried.
@main
struct CodexTests {
    static func main() async throws {
        if CommandLine.arguments.dropFirst().first == "app-server" {
            precondition(ProcessInfo.processInfo.environment["CURSOR_USAGE_TOKEN"] == nil)
            try serve()
            return
        }

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("AI Usage \(UUID())")
        let app = root.appendingPathComponent("Codex.app")
        let helper = app.appendingPathComponent("Contents/Resources/codex")
        let cli = root.appendingPathComponent("standalone")
        let broken = root.appendingPathComponent("broken")
        let fm = FileManager.default
        try fm.createDirectory(at: helper.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try await testSessions(root: root)
        try await testProviders(root: root)
        for file in [helper, cli, broken] {
            try fm.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[0]), to: file)
        }
        let alias = root.appendingPathComponent("alias")
        try fm.createSymbolicLink(at: alias, withDestinationURL: cli)
        func candidates(_ override: String? = nil, fallback: [URL] = []) -> [URL] {
            CodexExecutable.candidates(override: override, apps: [app, app], cli: fallback, trusted: { _ in true })
        }
        precondition(!CodexExecutable.isCodex(app), "Reject unsigned app")
        precondition(CodexExecutable.candidates(override: nil, apps: [app], cli: [cli],
                                                trusted: CodexExecutable.isCodex) == [cli])
        precondition(candidates(cli.path) == [cli])
        precondition(candidates("/does/not/exist", fallback: [cli, alias]).count == 2)
        let desktop = candidates()
        precondition(desktop.count == 1 && desktop.first?.lastPathComponent == "codex")
        let client = CodexAppServerClient { desktop }
        defer { client.stop() }
        let first = try await client.fetchLive()
        precondition(first.rateLimits.primary == nil && first.rateLimits.secondary?.usedPercent == 32)
        precondition(first.usage == nil, "Optional RPC failure must preserve real limits")
        let fetched = Date()
        let cached = CodexLocalData.empty.chooseLimits(liveLimits: first.rateLimits, liveLimitsAt: fetched,
                                                      now: fetched.addingTimeInterval(30), refreshFailed: true)
        precondition(!cached.live && cached.observedAt == fetched && cached.limits != nil)
        for age in [3599.0, 3600.0] {
            let choice = CodexLocalData.empty.chooseLimits(liveLimits: first.rateLimits, liveLimitsAt: fetched,
                                                           now: fetched.addingTimeInterval(age))
            precondition(choice.live == (age < 3600) && (choice.limits != nil) == choice.live)
        }
        let second = try await client.fetchLive()
        precondition(second.rateLimits.primary?.usedPercent == 0 && second.rateLimits.secondary?.windowMinutes == 10080)
        do {
            _ = try await client.fetchLive()
            preconditionFailure("An unrelated quota must not be used for Codex")
        } catch CodexAppServerError.noData {}
        client.stop()

        let missing = root.appendingPathComponent("missing")
        let fallback = CodexAppServerClient { [missing, broken, cli] }
        defer { fallback.stop() }
        let result = try await fallback.fetchLive()
        precondition(result.rateLimits.primary?.usedPercent == 44, "Standalone fallback after initialization failure")

        try fm.removeItem(at: helper)
        try fm.createSymbolicLink(at: helper, withDestinationURL: cli)
        precondition(candidates().isEmpty, "Reject a bundled path pointing outside the app")
        do {
            _ = try await CodexAppServerClient(binaries: { [] }).fetchLive()
            preconditionFailure("Missing helper")
        } catch CodexAppServerError.binaryNotFound {}

        let weekly = CodexRateWindow.windows(in: ["primary": ["used_percent": 23, "window_minutes": 10080,
                                                              "resets_at": 2000000000]])
        precondition(weekly?.0 == nil && weekly?.1?.usedPercent == 23)
        let secondary = CodexRateWindow.windows(in: ["secondary": ["usedPercent": 12, "resetsAt": 2000000000]])
        precondition(secondary?.1?.windowMinutes == 10080, "Weekly history must use the full week")
        precondition(CodexRateWindow.windows(in: ["primary": ["resetsAt": 2000000000]]) == nil)
        precondition(CodexRateWindow.windows(in: ["primary": ["resetsAt": 2000000000, "usedPercent": -5]]) == nil)
        precondition(CodexRateWindow.windows(in: ["primary": ["resetsAt": 2000000000, "usedPercent": false] as [String: Any]]) == nil)
        print("Passed Desktop discovery, signature rejection, stdio, CLI fallback and quota checks")
    }

    private static func serve() throws {
        precondition(Array(CommandLine.arguments.dropFirst()) == ["app-server", "--listen", "stdio://"])
        let name = URL(fileURLWithPath: CommandLine.arguments[0]).lastPathComponent
        var ready = false
        var reads = 0
        while let line = readLine() {
            let input = try JSONSerialization.jsonObject(with: Data(line.utf8)) as! [String: Any]
            let method = input["method"] as! String
            if method == "initialized" {
                ready = true
                continue
            }
            var output: [String: Any] = ["id": input["id"]!]
            switch method {
            case "initialize":
                if name == "broken" { output["error"] = ["message": "Unsupported server"] }
                else { output["result"] = ["userAgent": "fixture"] }
            case "account/rateLimits/read":
                precondition(ready)
                reads += 1
                let weekly = ["usedPercent": 32, "windowDurationMins": 10080, "resetsAt": 2000000000]
                let short = ["usedPercent": name == "standalone" ? 44 : 0, "resetsAt": 2000000000]
                if name == "codex" && reads == 1 {
                    output["result"] = ["rateLimitsByLimitId": ["codex": ["primary": weekly]],
                                        "rateLimits": ["primary": short]] as [String: Any]
                } else if reads == 3 {
                    output["result"] = ["rateLimitsByLimitId": ["other": ["primary": short]]]
                } else {
                    output["result"] = ["rateLimits": ["primary": short, "secondary": weekly]]
                }
            default:
                output["error"] = ["message": "Optional method unavailable"]
            }
            var data = try JSONSerialization.data(withJSONObject: output)
            data.append(10)
            try FileHandle.standardOutput.write(contentsOf: data)
        }
    }
}
