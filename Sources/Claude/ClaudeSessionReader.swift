import Foundation

struct ClaudeLocalData {
    let records: [ClaudeUsageRecord]
    let statusline: ClaudeStatuslineCache?
    let email: String

    var issue: ClaudeReadIssue? = nil
    var history = SessionHistory()
    var hasUsage: Bool { !records.isEmpty || !history.days.isEmpty }

    static let empty = ClaudeLocalData(records: [], statusline: nil, email: "")
}

enum ClaudeReadIssue: Equatable {
    case folder
    case files(Int)
    case statusline

    var message: String {
        switch self {
        case .folder: return localized("claude.readFolder")
        case .files(let count): return localized("claude.readFiles", String(count))
        case .statusline: return localized("claude.readStatusline")
        }
    }
}

// Retain incomplete lines until the next read of an append-only transcript.
actor ClaudeSessionReader {
    private struct FileState {
        var inode: UInt64
        let fileID: Int64
        var reader = JSONLReader()
        var records: [String: ClaudeUsageRecord] = [:]
    }

    private let configDirectory: URL
    private let homeDirectory: URL
    private var nextFileID: Int64 = 0
    private var archive: ClaudeArchive?
    private var archiveUnavailable = false
    private var cutoff = Date.distantPast
    private var cachedRecords: (recent: [ClaudeUsageRecord], history: SessionHistory)?
    private var files: [String: FileState] = [:]

    private static let assistantMarker = Data("\"assistant\"".utf8)
    private static let usageMarker = Data("\"usage\"".utf8)

    private static let isoFraction: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    init(
        configDirectory: URL? = nil,
        homeDirectory: URL? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        let home = homeDirectory ?? ClaudePaths.homeDirectory(environment: environment)
        self.homeDirectory = home
        self.configDirectory = configDirectory ?? ClaudePaths.configDirectory(environment: environment, home: home)
    }

    func read(now: Date = Date()) -> ClaudeLocalData {
        let boundary = SessionHistory.cutoff(at: now)
        if boundary != cutoff {
            if boundary < cutoff {
                files.removeAll()
                archive = nil
            }
            cutoff = boundary
            cachedRecords = nil
            for path in files.keys {
                guard var state = files[path] else { continue }
                for (id, record) in state.records where record.timestamp < boundary {
                    if archiveIfNeeded(record, file: state.fileID) { state.records[id] = nil }
                }
                if state.records.isEmpty { state.records = [:] }
                files[path] = state
            }
        }
        let result = readFiles()
        guard archive?.failed == true else { return result }
        // Never publish partial totals if the temporary index failed.
        files.removeAll()
        archive = nil
        archiveUnavailable = true
        cachedRecords = nil
        cutoff = .distantPast
        return readFiles()
    }

    private func readFiles() -> ClaudeLocalData {
        let fileManager = FileManager.default
        let projects = configDirectory.appendingPathComponent("projects", isDirectory: true)
        var fileURLs: [String: URL] = [:]

        var failed = 0
        var folderFailed = false

        do {
            _ = try fileManager.contentsOfDirectory(atPath: projects.path)
        } catch CocoaError.fileReadNoSuchFile {
            // Claude Code has not created any sessions yet.
        } catch {
            folderFailed = true
        }

        if !folderFailed,
           let enumerator = fileManager.enumerator(
               at: projects,
               includingPropertiesForKeys: [.isRegularFileKey],
               options: [],
               errorHandler: { url, _ in
                   if url.path != projects.path { failed += 1 }
                   return true
               }
           ) {
            for case let url as URL in enumerator {
                guard url.pathExtension.lowercased() == "jsonl" else { continue }
                guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey]),
                      values.isRegularFile == true else { continue }
                fileURLs[url.path] = url
            }
        }

        // Keep what was already read if the folder is temporarily unreadable.
        if !folderFailed {
            for key in files.keys where fileURLs[key] == nil {
                cachedRecords = nil
                if let removed = files.removeValue(forKey: key) { archive?.remove(file: removed.fileID) }
            }
        }

        for (path, url) in fileURLs {
            guard let attrs = try? fileManager.attributesOfItem(atPath: path),
                  let inode = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value,
                  let size = (attrs[.size] as? NSNumber)?.uint64Value else {
                failed += 1
                continue
            }

            var state: FileState
            if let existing = files[path], existing.inode == inode, size >= existing.reader.offset {
                state = existing
            } else {
                if let old = files[path] { archive?.remove(file: old.fileID) }
                cachedRecords = nil
                nextFileID += 1
                state = FileState(inode: inode, fileID: nextFileID)
            }

            if size > state.reader.offset {
                cachedRecords = nil
                var reader = state.reader
                do {
                    try reader.read(from: url) { line, number in
                        processLine(line, path: path, lineNumber: number, into: &state)
                    }
                } catch {
                    // Resume at the last processed chunk on the next refresh.
                    failed += 1
                }
                state.reader = reader
            }
            files[path] = state
        }

        let records = cachedRecords ?? mergeRecords()
        cachedRecords = records
        let cacheURL = configDirectory.appendingPathComponent("aiusage-statusline.json")
        let statusline = ClaudeStatuslineCache.read(from: cacheURL)
        let issue: ClaudeReadIssue?
        if folderFailed {
            issue = .folder
        } else if failed > 0 {
            issue = .files(failed)
        } else if statusline == nil, fileManager.fileExists(atPath: cacheURL.path) {
            issue = .statusline
        } else {
            issue = nil
        }
        return ClaudeLocalData(
            records: records.recent,
            statusline: statusline,
            email: readEmail(),
            issue: issue,
            history: records.history
        )
    }

    private func mergeRecords() -> (recent: [ClaudeUsageRecord], history: SessionHistory) {
        var merged: [String: ClaudeUsageRecord] = [:]
        for state in files.values {
            for record in state.records.values {
                if let existing = merged[record.key] {
                    if record.output >= existing.output { merged[record.key] = record }
                } else {
                    merged[record.key] = record
                }
            }
        }
        let history = archive?.resolve(overlapping: &merged) ?? SessionHistory()
        let recent = merged.values.sorted {
            if $0.timestamp == $1.timestamp { return $0.key < $1.key }
            return $0.timestamp < $1.timestamp
        }
        return (recent, history)
    }

    private func archiveIfNeeded(_ record: ClaudeUsageRecord, file: Int64) -> Bool {
        guard !archiveUnavailable, record.timestamp < cutoff else { return false }
        if archive == nil { archive = ClaudeArchive() }
        guard let archive else { archiveUnavailable = true; return false }
        archive.add(record, file: file)
        return true
    }

    private func processLine(
        _ line: Data.SubSequence,
        path: String,
        lineNumber: Int,
        into state: inout FileState
    ) {
        guard line.range(of: Self.assistantMarker) != nil,
              line.range(of: Self.usageMarker) != nil else { return }
        guard let raw = try? JSONSerialization.jsonObject(with: Data(line)),
              let object = raw as? [String: Any],
              (object["type"] as? String) == "assistant",
              (object["isApiErrorMessage"] as? Bool) != true,
              let message = object["message"] as? [String: Any],
              (message["isApiErrorMessage"] as? Bool) != true,
              let usage = message["usage"] as? [String: Any],
              let timestampString = object["timestamp"] as? String,
              let timestamp = Self.parseISO(timestampString) else { return }

        let rawModel = (message["model"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = rawModel.flatMap { $0.isEmpty ? nil : $0 } ?? "unknown"
        guard model != "<synthetic>" else { return }

        let input = Self.int64(usage["input_tokens"])
        let cacheWrite = Self.int64(usage["cache_creation_input_tokens"])
        let cacheRead = Self.int64(usage["cache_read_input_tokens"])
        let output = Self.int64(usage["output_tokens"])
        guard input + cacheWrite + cacheRead + output > 0 else { return }

        let messageID = Self.nonEmptyString(message["id"])
        let requestID = Self.nonEmptyString(object["requestId"]) ?? Self.nonEmptyString(object["request_id"])
        let key: String
        if let messageID {
            key = "m:\(messageID)"
        } else if let requestID {
            key = "r:\(requestID)"
        } else {
            key = "l:\(path):\(lineNumber)"
        }

        let session = Self.nonEmptyString(object["sessionId"])
            ?? Self.nonEmptyString(object["session_id"])
            ?? URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent

        let record = ClaudeUsageRecord(
            key: key,
            timestamp: timestamp,
            model: model,
            input: input,
            cacheWrite: cacheWrite,
            cacheRead: cacheRead,
            output: output,
            sessionID: session
        )
        if archiveIfNeeded(record, file: state.fileID) { return }
        if let existing = state.records[key] {
            if record.output >= existing.output { state.records[key] = record }
        } else {
            state.records[key] = record
        }
    }

    private static func nonEmptyString(_ value: Any?) -> String? {
        guard let string = value as? String else { return nil }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func int64(_ value: Any?) -> Int64 {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID() else { return 0 }
        let amount = number.int64Value
        return amount > 0 ? amount : 0
    }

    private static func parseISO(_ value: String) -> Date? {
        if let date = isoFraction.date(from: value) { return date }
        return isoPlain.date(from: value)
    }

    private var emails: [URL: (modified: Date, size: Int, email: String)] = [:]

    private func readEmail() -> String {
        for directory in [homeDirectory, configDirectory] {
            let url = directory.appendingPathComponent(".claude.json")
            guard let attrs = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                  let modified = attrs.contentModificationDate, let size = attrs.fileSize else {
                emails[url] = nil
                continue
            }
            if let cached = emails[url], cached.modified == modified, cached.size == size {
                if !cached.email.isEmpty { return cached.email }
                continue
            }
            guard let data = try? Data(contentsOf: url),
                  let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            let account = raw["oauthAccount"] as? [String: Any]
            let email = account?["emailAddress"] as? String ?? ""
            emails[url] = (modified, size, email)
            if !email.isEmpty { return email }
        }
        return ""
    }
}