import Foundation

func testSessions(root: URL) async throws {
    let fm = FileManager.default
    let start = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01 UTC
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
    _ = await claude.read(now: start)
    _ = await codex.read(now: start)
    func append(_ text: String, to file: URL) throws {
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }
    try append(row + "\n" + row, to: project)
    try append(token + "\n" + token, to: session)
    let partial = await claude.read(now: start)
    let unfinished = await codex.read(now: start)
    precondition(partial.records.isEmpty && unfinished.records.isEmpty)
    try append("\n", to: project)
    try append("\n", to: session)
    let duplicate = root.appendingPathComponent("projects/b.jsonl")
    try Data((row.replacingOccurrences(of: ":4", with: ":7") + "\n").utf8).write(to: duplicate)
    let merged = await claude.read(now: start)
    let complete = await codex.read(now: start)
    precondition(merged.records.count == 1 && merged.records.first?.output == 7)
    precondition(complete.records.count == 1 && complete.records.first?.total == 8)
    try fm.removeItem(at: duplicate)
    let remaining = await claude.read(now: start)
    precondition(remaining.records.first?.output == 4)
    for email in ["a@example.org", "changed@example.org"] {
        try Data(#"{"oauthAccount":{"emailAddress":"\#(email)"}}"#.utf8)
            .write(to: root.appendingPathComponent(".claude.json"))
        let updated = await claude.read(now: start)
        precondition(updated.email == email && updated.records.count == 1)
    }
    // A cached read must also advance the retention boundary on a quiet day.
    let later = start.addingTimeInterval(32 * 86400)
    let oldClaude = await claude.read(now: later)
    let oldCodex = await codex.read(now: later)
    precondition(oldClaude.records.isEmpty && oldClaude.history.lifetime == 4 && oldClaude.hasUsage)
    precondition(oldCodex.records.isEmpty && oldCodex.history.lifetime == 8)
    try Data((row.replacingOccurrences(of: ":4", with: ":7") + "\n").utf8).write(to: duplicate)
    let archivedDuplicate = await claude.read(now: later)
    precondition(archivedDuplicate.history.lifetime == 7 && archivedDuplicate.history.days.count == 1)
    try fm.removeItem(at: duplicate)
    let restored = await claude.read(now: later)
    precondition(restored.history.lifetime == 4)
    let recent = row.replacingOccurrences(of: "2026-01-01", with: "2026-02-01")
    try append(recent.replacingOccurrences(of: ":4", with: ":9") + "\n", to: project)
    let acrossBoundary = await claude.read(now: later)
    precondition(acrossBoundary.records.count == 1 && acrossBoundary.history.lifetime == 0)
    precondition(acrossBoundary.history.sessionCount(including: acrossBoundary.records.map(\.sessionID)) == 1)
    try append(token + "\n", to: session)
    let appended = await codex.read(now: later)
    precondition(appended.records.isEmpty && appended.history.lifetime == 16)
    try Data((row + "\n").utf8).write(to: project, options: .atomic)
    try Data((token + "\n").utf8).write(to: session, options: .atomic)
    let rewritten = await claude.read(now: later)
    let replaced = await codex.read(now: later)
    precondition(rewritten.history.lifetime == 4 && rewritten.records.isEmpty)
    precondition(replaced.history.lifetime == 8 && replaced.records.isEmpty)
    try fm.removeItem(at: session)
    try fm.removeItem(at: project)
    let deleted = await claude.read(now: later)
    let removed = await codex.read(now: later)
    precondition(!deleted.hasUsage && removed.history.days.isEmpty)
    if ProcessInfo.processInfo.environment["AI_USAGE_HISTORY_STRESS"] == "1" {
        var transcript = Data()
        for index in 0..<100_000 {
            transcript.append(contentsOf: (row.replacingOccurrences(of: #""id":"a""#, with: "\"id\":\"\(index)\"") + "\n").utf8)
        }
        try transcript.write(to: project)
        try Data(String(repeating: token + "\n", count: 100_000).utf8).write(to: session)
        for _ in 0..<3 {
            let c = await claude.read(now: later)
            let x = await codex.read(now: later)
            precondition(c.records.isEmpty && x.records.isEmpty)
            precondition(c.history.lifetime == 400_000 && x.history.lifetime == 800_000)
        }
        print("Verified 100,000 old rows per service and two cached reads")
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
