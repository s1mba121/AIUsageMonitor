import Foundation

func checkInstallerCleanup() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("AI-Usage-1.0.6-universal (1).dmg")
    let mount = "/Volumes/AI Usage Installer"
    func candidates(_ image: String, _ path: String) throws -> [InstallerCleanup] {
        let plist = ["images": [["image-path": image, "system-entities": [["mount-point": path]]] as [String: Any]]]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        return try InstallerCleanup.candidates(in: data, version: "1.0.6")
    }
    precondition(InstallerCleanup.installed(URL(fileURLWithPath: "/Applications/AI Usage.app")))
    precondition(!InstallerCleanup.installed(URL(fileURLWithPath: mount + "/AI Usage.app")))
    let other = try candidates(file.path, "/Volumes/Other")
    let old = try candidates(file.path.replacingOccurrences(of: "1.0.6", with: "1.0.5"), mount)
    let unrelated = try candidates("/tmp/other.dmg", mount)
    precondition(other.isEmpty && old.isEmpty && unrelated.isEmpty)
    let matches = try candidates(file.path, mount)
    precondition(matches.count == 1)
    let installer = matches[0]
    var ejected = false
    try installer.cleanUp(trash: false, eject: { ejected = $0.path == mount },
                          moveToTrash: { _ in preconditionFailure() })
    precondition(ejected)
    try Data([1]).write(to: file)
    do {
        try installer.cleanUp(trash: true, eject: { _ in throw CocoaError(.fileWriteUnknown) },
                              moveToTrash: { _ in preconditionFailure() })
        preconditionFailure()
    } catch CocoaError.fileWriteUnknown {}
    do {
        try installer.cleanUp(trash: true, eject: { _ in try Data([2, 3]).write(to: file, options: .atomic) },
                              moveToTrash: { _ in preconditionFailure() })
        preconditionFailure()
    } catch CocoaError.fileReadUnknown {}
    ejected = false
    var moved = false
    try installer.cleanUp(trash: true, eject: { _ in ejected = true }, moveToTrash: {
        precondition(ejected && $0.path == file.path)
        moved = true
    })
    precondition(moved)
    print("Passed installer cleanup checks")
}
