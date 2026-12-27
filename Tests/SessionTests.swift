import Foundation

func testSessions(root: URL) async throws {
    let fm = FileManager.default
    let claude = ClaudeSessionReader(configDirectory: root, homeDirectory: root)
    let codex = CodexSessionReader(home: root.path)
    let project = root.appendingPathComponent("projects/a.jsonl")
    let session = root.appendingPathComponent(".codex/sessions/a.jsonl")
    let row = #"{"timestamp":"2026-01-01T00:00:00Z","type":"assistant","message":{"id":"a","usage":{"output_tokens":4}}}"#
    let token = #"{"timestamp":"2026-01-01T00:00:00Z","type":"token_usage_record","payload":{"usage":{"input_tokens":8}}}"#
    for file in [project, session] {
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 32, count: (10 << 20) + 1).write(to: file)
    }
    _ = await claude.read()
    _ = await codex.read()
    func append(_ text: String, to file: URL) throws {
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }
    try append(row + "\n" + row, to: project)
    try append(token + "\n" + token, to: session)
    let partial = await claude.read()
    let unfinished = await codex.read()
    precondition(partial.records.isEmpty && unfinished.records.isEmpty)
    try append("\n", to: project)
    try append("\n", to: session)
    let duplicate = root.appendingPathComponent("projects/b.jsonl")
    try Data((row.replacingOccurrences(of: ":4", with: ":7") + "\n").utf8).write(to: duplicate)
    let merged = await claude.read()
    let complete = await codex.read()
    precondition(merged.records.count == 1 && merged.records.first?.output == 7)
    precondition(complete.records.count == 1 && complete.records.first?.total == 8)
    try fm.removeItem(at: duplicate)
    let remaining = await claude.read()
    precondition(remaining.records.first?.output == 4)
    for email in ["a@example.org", "changed@example.org"] {
        try Data(#"{"oauthAccount":{"emailAddress":"\#(email)"}}"#.utf8)
            .write(to: root.appendingPathComponent(".claude.json"))
        let updated = await claude.read()
        precondition(updated.email == email && updated.records.count == 1)
    }
    try await testStatusline(root: root)
    let cache = root.appendingPathComponent("aiusage-statusline.json")
    let captured = Date(timeIntervalSince1970: 1_800_000_000)
    try Data(#"{"rate_limits":{"five_hour":{"used_percentage":37,"resets_at":1800000100},"seven_day":{"used_percentage":64,"resets_at":1800600000},"spend_limit":{"used_percentage":84}}}"#.utf8).write(to: cache)
    try fm.setAttributes([.modificationDate: captured], ofItemAtPath: cache.path)
    for _ in 0..<2 {
        let local = await claude.read()
        let status = local.statusline!
        precondition(status.capturedAt == captured)
        func current(_ age: Double) -> ClaudeRateLimits? {
            status.rateLimits?.current(observedAt: status.capturedAt, now: captured.addingTimeInterval(age))
        }
        precondition(current(0)?.fiveHour?.usedPercent == 37 && current(100)?.fiveHour == nil)
        precondition(current(3599)?.sevenDay != nil && current(3599)?.spend != nil)
        precondition(current(3600) == nil && current(-1) == nil)
        precondition(status.rateLimits?.current(observedAt: nil, now: captured) == nil)
    }
    let now = Date()
    let window = ClaudeRateWindow(usedPercent: 110, resetsAt: now)
    precondition(ClaudeUsageMath.effectivePercent(window, now: now) == nil)
    precondition(ClaudeUsageMath.effectivePercent(window, now: now.addingTimeInterval(-1)) == 100)
}

@MainActor
func testStatusline(root: URL) throws {
    let controller = ClaudeStatuslineController(configDirectory: root, homeDirectory: root)
    let command = "echo aiusage-statusline.sh"
    let settings = #"{"statusLine":{"command":"\#(command)"},"other":true}"#
    try Data(settings.utf8).write(to: controller.settingsURL)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: controller.settingsURL.path)
    controller.enable()
    precondition(controller.isInstalled && controller.hasPreviousCommand)
    controller.disable()
    let attrs = try FileManager.default.attributesOfItem(atPath: controller.settingsURL.path)
    precondition(attrs[.posixPermissions] as? Int == 0o600)
    let restored = try JSONSerialization.jsonObject(with: Data(contentsOf: controller.settingsURL)) as! [String: Any]
    precondition((restored["statusLine"] as? [String: Any])?["command"] as? String == command)
    precondition(restored["other"] as? Bool == true && !controller.isInstalled)
}
