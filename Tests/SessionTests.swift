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
    let now = Date()
    let window = ClaudeRateWindow(usedPercent: 110, resetsAt: now)
    precondition(ClaudeUsageMath.effectivePercent(window, now: now) == nil)
    precondition(ClaudeUsageMath.effectivePercent(window, now: now.addingTimeInterval(-1)) == 100)
}
