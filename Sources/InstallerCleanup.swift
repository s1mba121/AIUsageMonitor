import AppKit

struct InstallerCleanup: Equatable, Sendable {
    let image: URL
    let mount: URL

    static func installed(_ app: URL) -> Bool {
        let parent = app.deletingLastPathComponent().standardizedFileURL.path
        return parent == "/Applications" || parent == NSHomeDirectory() + "/Applications"
    }

    static func candidates(in data: Data, version: String) throws -> [InstallerCleanup] {
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        let images = plist?["images"] as? [[String: Any]] ?? []
        let stem = NSRegularExpression.escapedPattern(for: "AI-Usage-\(version)-universal")
        return images.compactMap { entry in
            guard let path = entry["image-path"] as? String, path.hasPrefix("/"),
                  let entities = entry["system-entities"] as? [[String: Any]] else { return nil }
            let image = URL(fileURLWithPath: path, isDirectory: false)
            let mounts = entities.compactMap { $0["mount-point"] as? String }
            guard image.lastPathComponent.range(of: "^\(stem)(?: [0-9]+| \\([0-9]+\\))?\\.dmg$", options: .regularExpression) != nil,
                  mounts.count == 1, let path = mounts.first,
                  path.range(of: "^/Volumes/AI Usage Installer(?: [0-9]+)?$", options: .regularExpression) != nil
            else { return nil }
            return InstallerCleanup(image: image, mount: URL(fileURLWithPath: path, isDirectory: true))
        }
    }

    static func matchingImage(app: URL, version: String) throws -> InstallerCleanup? {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        task.arguments = ["info", "-plist"]
        task.standardOutput = pipe
        try task.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { return nil }
        let matches = try candidates(in: data, version: version).filter { candidate in
            let source = candidate.mount.appendingPathComponent("AI Usage.app")
            return ["Contents/Info.plist", "Contents/MacOS/AIUsage"].allSatisfy {
                FileManager.default.contentsEqual(atPath: source.appendingPathComponent($0).path,
                                                   andPath: app.appendingPathComponent($0).path)
            }
        }
        return matches.count == 1 ? matches.first : nil
    }

    private func imageIdentity() throws -> [FileAttributeKey: AnyHashable] {
        let attributes = try FileManager.default.attributesOfItem(atPath: image.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        var result: [FileAttributeKey: AnyHashable] = [:]
        for key in [FileAttributeKey.systemNumber, .systemFileNumber, .size, .modificationDate] {
            guard let value = attributes[key] as? AnyHashable else { throw CocoaError(.fileReadUnknown) }
            result[key] = value
        }
        return result
    }

    func cleanUp(trash: Bool, eject: (URL) throws -> Void, moveToTrash: (URL) throws -> Void) throws {
        let original = trash ? try imageIdentity() : nil
        try eject(mount)
        if let original {
            guard try imageIdentity() == original else { throw CocoaError(.fileReadUnknown) }
            try moveToTrash(image)
        }
    }

    @MainActor static func offerIfInstalled() {
        let app = Bundle.main.bundleURL
        let key = "checkedInstallerBuild"
        let defaults = UserDefaults.standard
        guard installed(app),
              let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              defaults.string(forKey: key) != build else { return }
        defaults.set(build, forKey: key)
        Task {
            guard let installer = await Task.detached(priority: .utility, operation: {
                try? matchingImage(app: app, version: version)
            }).value else { return }
            let alert = NSAlert()
            alert.messageText = localized("installer.title")
            alert.informativeText = localized("installer.detail", installer.image.path)
            alert.addButton(withTitle: localized("installer.eject"))
            alert.addButton(withTitle: localized("installer.trash"))
            alert.addButton(withTitle: localized("installer.keep")).keyEquivalent = "\u{1b}"
            NSApp.activate(ignoringOtherApps: true)
            let response = alert.runModal()
            guard response == .alertFirstButtonReturn || response == .alertSecondButtonReturn else { return }
            let trash = response == .alertSecondButtonReturn
            do {
                try await Task.detached(priority: .utility) {
                    guard try matchingImage(app: app, version: version) == installer else {
                        throw CocoaError(.fileReadNoSuchFile)
                    }
                    try installer.cleanUp(trash: trash, eject: { url in
                        try NSWorkspace.shared.unmountAndEjectDevice(at: url)
                    }, moveToTrash: { url in
                        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                    })
                }.value
            } catch {
                let warning = NSAlert()
                warning.messageText = localized("installer.failed")
                warning.informativeText = localized("installer.retry", error.localizedDescription)
                warning.runModal()
            }
        }
    }
}
