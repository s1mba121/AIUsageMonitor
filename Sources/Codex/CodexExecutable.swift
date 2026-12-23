import AppKit
import Security

enum CodexExecutable {
    private static let bundleID = "com.openai.codex"

    static func installed() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let paths = [
            home.appendingPathComponent("Applications/Codex.app"),
            URL(fileURLWithPath: "/Applications/Codex.app")
        ] + NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID)
        let cli = [
            ".local/bin/codex", ".codex/packages/standalone/current/bin/codex", ".codex/bin/codex",
            ".npm-global/bin/codex", ".bun/bin/codex", ".cargo/bin/codex"
        ].map { home.appendingPathComponent($0) } + [
            "/opt/homebrew/bin/codex", "/usr/local/bin/codex", "/usr/bin/codex"
        ].map { URL(fileURLWithPath: $0) }
        return candidates(override: ProcessInfo.processInfo.environment["CODEX_USAGE_CODEX_BIN"],
                          apps: paths, cli: cli, trusted: isCodex)
    }

    static func candidates(override: String?, apps: [URL], cli: [URL], trusted: (URL) -> Bool) -> [URL] {
        func executable(_ url: URL) -> Bool {
            FileManager.default.isExecutableFile(atPath: url.path) &&
                (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
        if let override, !override.isEmpty {
            let url = URL(fileURLWithPath: override)
            if executable(url.resolvingSymlinksInPath()) { return [url] }
        }

        var seenApps = Set<URL>()
        var binaries: [URL] = []
        for app in apps {
            let bundle = app.resolvingSymlinksInPath()
            guard seenApps.insert(bundle).inserted else { continue }
            let helper = bundle.appendingPathComponent("Contents/Resources/codex").resolvingSymlinksInPath()
            guard helper.path.hasPrefix(bundle.path + "/"), executable(helper), trusted(bundle) else { continue }
            binaries.append(helper)
        }
        var seen = Set<String>()
        return (binaries + cli).filter {
            let file = $0.resolvingSymlinksInPath()
            return executable(file) && seen.insert(file.path).inserted
        }
    }

    // Launch Services can return arbitrary bundles claiming the same identifier.
    static func isCodex(_ bundle: URL) -> Bool {
        let rule = "identifier \"\(bundleID)\" and anchor apple generic and certificate leaf[subject.OU] = \"2DC432GLL2\""
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let flags = SecCSFlags()
        guard SecStaticCodeCreateWithPath(bundle as CFURL, flags, &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(rule as CFString, flags, &requirement) == errSecSuccess,
              let requirement else { return false }
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }
}
