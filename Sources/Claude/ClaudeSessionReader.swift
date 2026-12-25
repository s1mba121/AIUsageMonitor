import Foundation

struct ClaudeLocalData {
    let records: [ClaudeUsageRecord]
    let statusline: ClaudeStatuslineCache?
    let email: String

    var issue: ClaudeReadIssue? = nil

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
        var offset: UInt64 = 0
        var pending = Data()
        var lineIndex = 0
        var records: [String: ClaudeUsageRecord] = [:]
    }

    private static let chunkSize = 1 << 20

    private let configDirectory: URL
    private let homeDirectory: URL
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

    func read() -> ClaudeLocalData {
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
                files.removeValue(forKey: key)
            }
        }

        for (path, url) in fileURLs {
            guard let attrs = try? fileManager.attributesOfItem(atPath: path),
                  let inode = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value,
                  let size = (attrs[.size] as? NSNumber)?.uint64Value else {
                failed += 1
                continue
            }

            var state = files[path] ?? FileState(inode: inode)
            if state.inode != inode || size < state.offset {
                state = FileState(inode: inode)
            }

            if size > state.offset {
                do {
                    try readNewData(from: url, into: &state)
                } catch {
                    // The offset covers only processed chunks, so the next refresh resumes there.
                    failed += 1
                }
            }
            files[path] = state
        }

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
        let records = merged.values.sorted {
            if $0.timestamp == $1.timestamp { return $0.key < $1.key }
            return $0.timestamp < $1.timestamp
        }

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
            records: records,
            statusline: statusline,
            email: Self.readEmail(home: homeDirectory, config: configDirectory),
            issue: issue
        )
    }

    // Reads in fixed-size chunks so that large transcripts never sit in memory as a whole.
    private func readNewData(from url: URL, into state: inout FileState) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: state.offset)
        var more = true
        while more {
            // The actor's thread does not drain Foundation temporaries by itself.
            try autoreleasepool {
                guard let chunk = try handle.read(upToCount: Self.chunkSize), !chunk.isEmpty else {
                    more = false
                    return
                }
                state.offset += UInt64(chunk.count)
                process(chunk: chunk, path: url.path, into: &state)
            }
        }
    }

    private func process(chunk: Data, path: String, into state: inout FileState) {
        var buffer = state.pending
        state.pending = Data()
        let scanned = buffer.count
        buffer.append(chunk)

        var lineStart = buffer.startIndex
        // The pending part is already known to have no newline.
        var searchStart = buffer.index(buffer.startIndex, offsetBy: scanned)
        while let newline = buffer[searchStart...].firstIndex(of: 0x0A) {
            state.lineIndex += 1
            if newline > lineStart {
                processLine(
                    buffer[lineStart..<newline],
                    path: path,
                    lineNumber: state.lineIndex,
                    into: &state
                )
            }
            lineStart = buffer.index(after: newline)
            searchStart = lineStart
        }
        state.pending = lineStart < buffer.endIndex ? Data(buffer[lineStart...]) : Data()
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

    private static func readEmail(home: URL, config: URL) -> String {
        let candidates = [
            home.appendingPathComponent(".claude.json"),
            config.appendingPathComponent(".claude.json")
        ]
        for url in candidates {
            guard let data = try? Data(contentsOf: url),
                  let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let account = raw["oauthAccount"] as? [String: Any],
                  let email = account["emailAddress"] as? String,
                  !email.isEmpty else { continue }
            return email
        }
        return ""
    }
}