import Foundation
import Combine

enum ClaudeSetupError: Error, Equatable {
    case invalidSettings
    case unsupportedStatusLine
    case fileSystem

    var messageKey: String {
        switch self {
        case .invalidSettings: return "claude.settingsInvalid"
        case .unsupportedStatusLine: return "claude.statuslineUnsupported"
        case .fileSystem: return "claude.setupFailed"
        }
    }
}

struct ClaudeStatuslineCache {
    let rateLimits: ClaudeRateLimits?
    let capturedAt: Date?
    let modelName: String?

    static func read(from url: URL) -> ClaudeStatuslineCache? {
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        // The bridge replaces the file atomically. Read the timestamp from the same inode.
        var metadata = stat()
        guard fstat(file.fileDescriptor, &metadata) == 0,
              let data = try? file.readToEnd() else { return nil }
        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let object = raw as? [String: Any] else { return nil }
        let modified = metadata.st_mtimespec
        let captured = Date(timeIntervalSince1970: Double(modified.tv_sec) + Double(modified.tv_nsec) / 1e9)
        return parse(object, capturedAt: captured)
    }

    static func parse(_ object: [String: Any], capturedAt: Date?) -> ClaudeStatuslineCache {
        let model = object["model"] as? [String: Any]
        return ClaudeStatuslineCache(
            rateLimits: parseRateLimits(object["rate_limits"] as? [String: Any]),
            capturedAt: capturedAt,
            modelName: model?["display_name"] as? String
        )
    }

    private static func parseRateLimits(_ raw: [String: Any]?) -> ClaudeRateLimits? {
        guard let raw else { return nil }
        let fiveHour = parseWindow(raw["five_hour"])
        let sevenDay = parseWindow(raw["seven_day"])
        let spend = parseSpend(raw["spend_limit"])
        guard fiveHour != nil || sevenDay != nil || spend != nil else { return nil }
        return ClaudeRateLimits(fiveHour: fiveHour, sevenDay: sevenDay, spend: spend)
    }

    private static func parseWindow(_ raw: Any?) -> ClaudeRateWindow? {
        guard let window = raw as? [String: Any],
              let used = number(window["used_percentage"] ?? window["used_percent"]),
              used >= 0,
              let reset = date(window["resets_at"]) else { return nil }
        return ClaudeRateWindow(usedPercent: used, resetsAt: reset)
    }

    private static func parseSpend(_ raw: Any?) -> ClaudeSpendLimit? {
        guard let spend = raw as? [String: Any] else { return nil }
        let usedUSD = number(spend["used_usd"])
        let limitUSD = number(spend["limit_usd"])
        var used = number(spend["used_percentage"] ?? spend["used_percent"])
        if used == nil, let usedUSD, let limitUSD, limitUSD > 0 {
            used = usedUSD / limitUSD * 100
        }
        guard let used, used >= 0 else { return nil }
        return ClaudeSpendLimit(
            usedPercent: used,
            resetsAt: date(spend["resets_at"]),
            usedUSD: usedUSD,
            limitUSD: limitUSD,
            period: spend["period"] as? String
        )
    }

    private static func number(_ value: Any?) -> Double? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        let value = n.doubleValue
        return value.isFinite ? value : nil
    }

    private static func date(_ value: Any?) -> Date? {
        guard let raw = number(value), raw > 0 else { return nil }
        let seconds = raw > 100_000_000_000 ? raw / 1000 : raw
        return Date(timeIntervalSince1970: seconds)
    }
}

@MainActor
final class ClaudeStatuslineController: ObservableObject {
    let configDirectory: URL
    let homeDirectory: URL

    @Published private(set) var isInstalled = false
    @Published private(set) var hasExistingStatusLine = false
    @Published private(set) var cacheUpdatedAt: Date?
    @Published private(set) var lastError: ClaudeSetupError?

    var onChange: (() -> Void)?

    var settingsURL: URL { configDirectory.appendingPathComponent("settings.json") }
    var scriptURL: URL { configDirectory.appendingPathComponent("aiusage-statusline.sh") }
    var previousURL: URL { configDirectory.appendingPathComponent("aiusage-statusline-previous") }
    var cacheURL: URL { configDirectory.appendingPathComponent("aiusage-statusline.json") }

    var hasPreviousCommand: Bool {
        guard let data = try? Data(contentsOf: previousURL),
              let text = String(data: data, encoding: .utf8) else { return false }
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var commandString: String { Self.shellQuote(scriptURL.path) }

    init(
        configDirectory: URL? = nil,
        homeDirectory: URL? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        let home = homeDirectory ?? ClaudePaths.homeDirectory(environment: environment)
        self.homeDirectory = home
        self.configDirectory = configDirectory ?? ClaudePaths.configDirectory(environment: environment, home: home)
        refreshState()
    }

    func refreshState() {
        let root = (try? loadSettings()) ?? nil
        let statusLine = root?["statusLine"] as? [String: Any]
        let command = statusLine?["command"] as? String
        let installed = command.map(isOurCommand) ?? false
        let existing = command.map { !$0.isEmpty && !isOurCommand($0) } ?? false
        let updated = (try? FileManager.default.attributesOfItem(atPath: cacheURL.path)[.modificationDate]) as? Date

        if isInstalled != installed { isInstalled = installed }
        if hasExistingStatusLine != existing { hasExistingStatusLine = existing }
        if cacheUpdatedAt != updated { cacheUpdatedAt = updated }
    }

    func enable() {
        do {
            try performEnable()
            lastError = nil
        } catch let error as ClaudeSetupError {
            lastError = error
        } catch {
            lastError = .fileSystem
        }
        refreshState()
        if lastError == nil { onChange?() }
    }

    func disable() {
        do {
            try performDisable()
            lastError = nil
        } catch let error as ClaudeSetupError {
            lastError = error
        } catch {
            lastError = .fileSystem
        }
        refreshState()
        if lastError == nil { onChange?() }
    }

    func clearError() {
        if lastError != nil { lastError = nil }
    }

    private func performEnable() throws {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: configDirectory, withIntermediateDirectories: true)
        } catch {
            throw ClaudeSetupError.fileSystem
        }

        let root = try loadSettings()
        var existing: [String: Any]?
        if let raw = root["statusLine"], !(raw is NSNull) {
            guard let statusLine = raw as? [String: Any] else { throw ClaudeSetupError.unsupportedStatusLine }
            if let type = statusLine["type"], !(type is NSNull) {
                guard let text = type as? String, text == "command" else { throw ClaudeSetupError.unsupportedStatusLine }
            }
            if let command = statusLine["command"], !(command is NSNull), !(command is String) {
                throw ClaudeSetupError.unsupportedStatusLine
            }
            existing = statusLine
        }

        let existingCommand = existing?["command"] as? String
        let ours = existingCommand.map(isOurCommand) ?? false
        if let existingCommand, !existingCommand.isEmpty, !ours {
            try writePrivate(Data(existingCommand.utf8), to: previousURL, permissions: 0o600)
        } else if !ours {
            try? fm.removeItem(at: previousURL)
        }

        try writeScript()

        let ourCommand = commandString
        let unchanged = ours
            && existing?["command"] as? String == ourCommand
            && existing?["type"] as? String == "command"
        if !unchanged {
            var statusLine = existing ?? [:]
            statusLine["type"] = "command"
            statusLine["command"] = ourCommand
            var updated = root
            updated["statusLine"] = statusLine
            try writeSettings(updated)
        }
    }

    private func performDisable() throws {
        let fm = FileManager.default
        let root = try loadSettings()
        if let raw = root["statusLine"], let statusLine = raw as? [String: Any],
           let command = statusLine["command"] as? String, isOurCommand(command) {
            var updated = root
            var next = statusLine
            if let previousData = try? Data(contentsOf: previousURL),
               let previous = String(data: previousData, encoding: .utf8),
               !previous.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                next["command"] = previous
                if next["type"] == nil || next["type"] is NSNull { next["type"] = "command" }
                updated["statusLine"] = next
            } else {
                updated.removeValue(forKey: "statusLine")
            }
            try writeSettings(updated)
        }

        do {
            for url in [scriptURL, previousURL, cacheURL] where fm.fileExists(atPath: url.path) {
                try fm.removeItem(at: url)
            }
            if let items = try? fm.contentsOfDirectory(at: configDirectory, includingPropertiesForKeys: nil) {
                for url in items where url.lastPathComponent.hasPrefix("aiusage-statusline.json.tmp.") {
                    try? fm.removeItem(at: url)
                }
            }
        } catch {
            throw ClaudeSetupError.fileSystem
        }
    }

    private func loadSettings() throws -> [String: Any] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: settingsURL.path) else { return [:] }
        let data: Data
        do {
            data = try Data(contentsOf: settingsURL)
        } catch {
            throw ClaudeSetupError.fileSystem
        }
        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let root = raw as? [String: Any] else { throw ClaudeSetupError.invalidSettings }
        return root
    }

    private func writeSettings(_ root: [String: Any]) throws {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: configDirectory, withIntermediateDirectories: true)
            let permissions = (try? fm.attributesOfItem(atPath: settingsURL.path))?[.posixPermissions]
            var data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
            data.append(0x0A)
            try data.write(to: settingsURL, options: .atomic)
            if let permissions {
                try? fm.setAttributes([.posixPermissions: permissions], ofItemAtPath: settingsURL.path)
            }
        } catch {
            throw ClaudeSetupError.fileSystem
        }
    }

    private func writeScript() throws {
        let script = """
        #!/bin/sh
        # Managed by AI Usage. Captures Claude Code status line JSON for local usage display.
        umask 077
        cache=\(Self.shellQuote(cacheURL.path))
        previous=\(Self.shellQuote(previousURL.path))
        tmp="${cache}.tmp.$$"
        if cat > "$tmp"; then
          mv -f "$tmp" "$cache" || rm -f "$tmp"
        else
          rm -f "$tmp"
        fi
        if [ -s "$previous" ] && [ -f "$cache" ]; then
          /bin/sh -c "$(cat "$previous")" < "$cache" || true
        fi
        exit 0
        """
        try writePrivate(Data(script.utf8), to: scriptURL, permissions: 0o700)
    }

    private func writePrivate(_ data: Data, to url: URL, permissions: Int) throws {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: configDirectory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            try fm.setAttributes([.posixPermissions: NSNumber(value: permissions)], ofItemAtPath: url.path)
        } catch {
            throw ClaudeSetupError.fileSystem
        }
    }

    private func isOurCommand(_ command: String) -> Bool {
        command == commandString
    }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
