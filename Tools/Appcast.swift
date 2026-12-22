import Foundation
import CryptoKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let environment = ProcessInfo.processInfo.environment
guard let secret = environment["SPARKLE_PRIVATE_KEY"],
      let data = Data(base64Encoded: secret.trimmingCharacters(in: .whitespacesAndNewlines)),
      let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: data) else {
    fail("Missing or invalid SPARKLE_PRIVATE_KEY in the release environment.")
}
let plist = try Data(contentsOf: URL(fileURLWithPath: "Info.plist"))
guard let info = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any],
      let version = info["CFBundleShortVersionString"] as? String,
      let build = info["CFBundleVersion"] as? String,
      let minimum = info["LSMinimumSystemVersion"] as? String,
      let publicKey = info["SUPublicEDKey"] as? String,
      key.publicKey.rawRepresentation.base64EncodedString() == publicKey else {
    fail("The Sparkle signing key must match SUPublicEDKey in Info.plist.")
}
if CommandLine.arguments.last == "--validate" { exit(0) }

let directory = URL(fileURLWithPath: "build/packages/release", isDirectory: true)
let name = "AI-Usage-\(version)-universal.zip"
let archive = try Data(contentsOf: directory.appendingPathComponent(name))
let signature = try key.signature(for: archive)
guard !archive.isEmpty, key.publicKey.isValidSignature(signature, for: archive) else {
    fail("Update signature verification failed.")
}
let repo = "https://github.com/s1mba121/AIUsageMonitor"
let feed = """
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>AI Usage</title>
    <link>\(repo)/releases</link>
    <item>
      <title>AI Usage \(version)</title>
      <sparkle:version>\(build)</sparkle:version>
      <sparkle:shortVersionString>\(version)</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>\(minimum)</sparkle:minimumSystemVersion>
      <enclosure url="\(repo)/releases/download/v\(version)/\(name)"
                 length="\(archive.count)" type="application/octet-stream"
                 sparkle:edSignature="\(signature.base64EncodedString())"/>
    </item>
  </channel>
</rss>
"""
try feed.write(to: directory.appendingPathComponent("appcast.xml"), atomically: true, encoding: .utf8)
