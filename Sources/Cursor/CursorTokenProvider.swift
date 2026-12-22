import Foundation
import Security
import LocalAuthentication
import CommonCrypto
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum CursorTokenError: LocalizedError {
    case cursorNotFound
    case stateValueMissing(String)
    case keychainDenied(OSStatus)
    case decryptionFailed
    case refreshFailed(String)

    var errorDescription: String? {
        switch self {
        case .cursorNotFound:
            return "Не найдена база Cursor. Установлен ли Cursor?"
        case .stateValueMissing(let key):
            return "В базе Cursor нет значения \(key). Войдите в Cursor."
        case .keychainDenied(let status):
            if status == errSecUserCanceled {
                return "Доступ к Keychain отменён. Нажмите «Обновить» и разрешите доступ."
            }
            if status == errSecItemNotFound {
                return "В Keychain нет ключа Cursor Safe Storage. Запустите Cursor и войдите в аккаунт."
            }
            return "Keychain вернул ошибку \(status). Разрешите доступ приложению."
        case .decryptionFailed:
            return "Не удалось расшифровать токен Cursor."
        case .refreshFailed(let message):
            return "Не удалось обновить токен Cursor: \(message)"
        }
    }
}

actor CursorTokenProvider {
    private let dbPath: String
    private var cachedKeychainPassword: String?
    private var cachedAccessToken: String?
    private var cachedEmail: String?

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        dbPath = home
            .appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")
            .path
    }

    func email() -> String {
        if let cachedEmail { return cachedEmail }
        let value = (try? stateValue("cursorAuth/cachedEmail")) ?? ""
        cachedEmail = value
        return value
    }

    func accessToken(forceReload: Bool = false) throws -> String {
        if let override = ProcessInfo.processInfo.environment["CURSOR_USAGE_TOKEN"],
           !override.isEmpty {
            return override
        }
        if !forceReload, let cachedAccessToken {
            return cachedAccessToken
        }
        let raw = try stateValue("cursorAuth/accessToken")
        let token = try decryptIfNeeded(raw)
        cachedAccessToken = token
        return token
    }

    func refreshAccessToken() async throws -> String {
        let rawRefresh = try stateValue("cursorAuth/refreshToken")
        let refreshToken = try decryptIfNeeded(rawRefresh)

        var request = URLRequest(url: URL(string: "https://api2.cursor.sh/oauth/token")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: String] = [
            "grant_type": "refresh_token",
            "client_id": "KbZUR41cY7W6zRSdpSUJ7I7mLYBKOCmB",
            "refresh_token": refreshToken,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw CursorTokenError.refreshFailed("нет ответа")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw CursorTokenError.refreshFailed("HTTP \(http.statusCode)")
        }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CursorTokenError.refreshFailed("неожиданный ответ")
        }
        let shouldLogout = object["shouldLogout"] as? Bool ?? false
        guard let token = object["access_token"] as? String, !token.isEmpty, !shouldLogout else {
            throw CursorTokenError.refreshFailed("сессия истекла, войдите в Cursor заново")
        }
        cachedAccessToken = token
        return token
    }

    // MARK: - SQLite

    private func stateValue(_ key: String) throws -> String {
        guard FileManager.default.fileExists(atPath: dbPath) else {
            throw CursorTokenError.cursorNotFound
        }
        var firstError: Error?
        do {
            return try queryStateValue(key, immutable: false)
        } catch {
            firstError = error
        }
        // Когда Cursor закрыт, рядом с WAL-базой нет -shm/-wal, и SQLite в режиме
        // read-only не может её открыть. В этот момент WAL уже применён к основной
        // базе, поэтому безопасно дочитать значение как immutable.
        if isWALMissingOrEmpty, let value = try? queryStateValue(key, immutable: true) {
            return value
        }
        throw firstError ?? CursorTokenError.stateValueMissing(key)
    }

    private var isWALMissingOrEmpty: Bool {
        let attrs = try? FileManager.default.attributesOfItem(atPath: dbPath + "-wal")
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        return size == 0
    }

    private func queryStateValue(_ key: String, immutable: Bool) throws -> String {
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | (immutable ? SQLITE_OPEN_URI : 0)
        let path = immutable ? URL(fileURLWithPath: dbPath).absoluteString + "?immutable=1" : dbPath
        let openResult = sqlite3_open_v2(path, &db, flags, nil)
        guard openResult == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            throw CursorTokenError.cursorNotFound
        }
        defer { sqlite3_close(db) }

        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let sql = "SELECT value FROM ItemTable WHERE key = ? LIMIT 1;"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw CursorTokenError.stateValueMissing(key)
        }
        sqlite3_bind_text(statement, 1, key, -1, SQLITE_TRANSIENT)
        guard sqlite3_step(statement) == SQLITE_ROW,
              let cString = sqlite3_column_text(statement, 0) else {
            throw CursorTokenError.stateValueMissing(key)
        }
        return String(cString: cString)
    }

    // MARK: - Keychain / safe storage

    private func decryptIfNeeded(_ value: String) throws -> String {
        let prefix = "cursor-safe-storage:v1:"
        guard value.hasPrefix(prefix) else {
            // Older Cursor builds stored the JWT in plain text.
            return value
        }
        guard let blob = Data(base64Encoded: String(value.dropFirst(prefix.count))),
              blob.starts(with: Data("v10".utf8)) else {
            throw CursorTokenError.decryptionFailed
        }
        let ciphertext = Data(blob.dropFirst(3))
        let password = try keychainPassword()
        let key = pbkdf2(password: password)
        guard let plain = aesDecrypt(ciphertext, key: key),
              let token = String(data: plain, encoding: .utf8),
              !token.isEmpty else {
            // The Keychain entry could have rotated since we cached it.
            cachedKeychainPassword = nil
            let freshPassword = try keychainPassword()
            let freshKey = pbkdf2(password: freshPassword)
            guard let plain = aesDecrypt(ciphertext, key: freshKey),
                  let token = String(data: plain, encoding: .utf8),
                  !token.isEmpty else {
                throw CursorTokenError.decryptionFailed
            }
            return token
        }
        return token
    }

    private func keychainPassword() throws -> String {
        if let cachedKeychainPassword { return cachedKeychainPassword }
        let context = LAContext()
        context.localizedReason = "AI Usage читает токен Cursor, чтобы показать расход токенов."
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Cursor Safe Storage",
            kSecAttrAccount as String: "Cursor",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationContext as String: context,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data,
              let password = String(data: data, encoding: .utf8) else {
            throw CursorTokenError.keychainDenied(status)
        }
        cachedKeychainPassword = password
        return password
    }

    private func pbkdf2(password: String) -> [UInt8] {
        var key = [UInt8](repeating: 0, count: 16)
        let passwordBytes = Array(password.utf8)
        let salt = Array("saltysalt".utf8)
        CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2),
            passwordBytes, passwordBytes.count,
            salt, salt.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1),
            1003,
            &key, key.count
        )
        return key
    }

    private func aesDecrypt(_ data: Data, key: [UInt8]) -> Data? {
        let iv = [UInt8](repeating: 0x20, count: 16)
        var output = [UInt8](repeating: 0, count: data.count + kCCBlockSizeAES128)
        var outputLength = 0
        let status = data.withUnsafeBytes { raw -> CCCryptorStatus in
            guard let base = raw.baseAddress else { return CCCryptorStatus(kCCParamError) }
            return CCCrypt(
                CCOperation(kCCDecrypt),
                CCAlgorithm(kCCAlgorithmAES),
                CCOptions(kCCOptionPKCS7Padding),
                key, key.count,
                iv,
                base, data.count,
                &output, output.count,
                &outputLength
            )
        }
        guard status == kCCSuccess else { return nil }
        return Data(output.prefix(outputLength))
    }
}
