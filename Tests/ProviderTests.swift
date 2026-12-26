import Foundation
import SQLite3

private final class CursorFixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        let status = url.lastPathComponent == "unauthorized" ? 401 : 200
        let body: String
        switch url.lastPathComponent {
        case "token": body = #"{"access_token":"renewed"}"#
        case "GetCurrentPeriodUsage": body = #"{"planUsage":{"totalPercentUsed":37}}"#
        case "invalid": body = "[]"
        default: body = "{}"
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
func testProviders(root: URL) async throws {
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set("cursor", forKey: "menuBarMode")
    precondition(AppSettings.hiddenProviders(in: defaults) == ["codex"])
    defaults.set(["claude"], forKey: "menuBarHiddenProviders")
    precondition(AppSettings.hiddenProviders(in: defaults) == ["claude"])

    precondition(MenuBarOptions.load(from: defaults) == MenuBarOptions())
    let options = MenuBarOptions(mode: .single, order: ["codex", "cursor"], singleID: "cursor",
                                 limits: ["codex": [.week]], rings: true, colors: true)
    options.save(to: defaults)
    precondition(MenuBarOptions.load(from: defaults) == options)
    precondition(AppSettings.hiddenProviders(in: defaults) == ["claude"])
    defaults.set(Data("broken".utf8), forKey: "menuBarOptions")
    precondition(MenuBarOptions.load(from: defaults) == MenuBarOptions())

    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [CursorFixture.self]
    let session = URLSession(configuration: config)
    defer { session.invalidateAndCancel() }
    let api = CursorAPIClient(token: "fixture", session: session)
    let snapshot = try await api.fetchSnapshot(email: "")
    precondition(snapshot.percent == 37)
    do {
        _ = try await api.postJSON("unauthorized")
        preconditionFailure("Expected authentication failure")
    } catch CursorAPIError.unauthorized {}
    do {
        _ = try await api.postJSON("invalid")
        preconditionFailure("Expected invalid response")
    } catch CursorAPIError.badResponse {}

    let folder = root.appendingPathComponent("Library/Application Support/Cursor/User/globalStorage")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var db: OpaquePointer?
    precondition(sqlite3_open(folder.appendingPathComponent("state.vscdb").path, &db) == SQLITE_OK)
    defer { sqlite3_close(db) }
    func execute(_ sql: String) {
        precondition(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
    }
    execute("CREATE TABLE ItemTable (key TEXT PRIMARY KEY, value TEXT)")
    execute("INSERT INTO ItemTable VALUES ('cursorAuth/refreshToken', 'cursor-safe-storage:v1:invalid')")
    let provider = CursorTokenProvider(home: root, session: session)
    do {
        _ = try await provider.refreshAccessToken()
        preconditionFailure("Expected malformed storage rejection before Keychain access")
    } catch CursorTokenError.decryptionFailed {}
    execute("UPDATE ItemTable SET value = 'fixture'")
    let renewed = try await provider.refreshAccessToken()
    precondition(renewed == "renewed")
}
