import Foundation
import SQLite3

// Keep old message identities outside the Swift heap so duplicate transcripts
// still resolve to the highest output count, including after a file disappears.
// SQLite's empty filename creates a private temporary database deleted on close.
final class ClaudeArchive {
    private let db: OpaquePointer
    private var insert: OpaquePointer?
    private var lookup: OpaquePointer?
    private var cached: SessionHistory?
    // Avoid re-querying the cold index for every unchanged recent message on append.
    private var recentOnly = Set<String>()
    private(set) var failed = false
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init?() {
        var handle: OpaquePointer?
        guard sqlite3_open("", &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            return nil
        }
        db = handle
        let schema = """
            PRAGMA cache_size = -1024;
            PRAGMA journal_mode = OFF;
            CREATE TABLE usage (key TEXT, file INTEGER, day REAL, total INTEGER, output INTEGER, session TEXT,
                                PRIMARY KEY (key, file)) WITHOUT ROWID;
            CREATE INDEX by_file ON usage(file);
            BEGIN;
            """
        let upsert = """
            INSERT INTO usage VALUES (?,?,?,?,?,?) ON CONFLICT(key,file) DO UPDATE SET
            day=excluded.day, total=excluded.total, output=excluded.output, session=excluded.session
            WHERE excluded.output >= usage.output
            """
        let query = "SELECT day,total,output,session FROM usage WHERE key=? ORDER BY output DESC,file DESC LIMIT 1"
        guard sqlite3_exec(db, schema, nil, nil, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, upsert, -1, &insert, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, query, -1, &lookup, nil) == SQLITE_OK else { return nil }
    }

    deinit {
        sqlite3_finalize(insert)
        sqlite3_finalize(lookup)
        sqlite3_close(db)
    }

    func add(_ record: ClaudeUsageRecord, file: Int64) {
        guard !failed else { return }
        cached = nil
        recentOnly.remove(record.key)
        defer { sqlite3_reset(insert) }
        let day = Calendar.current.startOfDay(for: record.timestamp)
        guard sqlite3_bind_text(insert, 1, record.key, -1, transient) == SQLITE_OK,
              sqlite3_bind_int64(insert, 2, file) == SQLITE_OK,
              sqlite3_bind_double(insert, 3, day.timeIntervalSince1970) == SQLITE_OK,
              sqlite3_bind_int64(insert, 4, record.total) == SQLITE_OK,
              sqlite3_bind_int64(insert, 5, record.output) == SQLITE_OK,
              sqlite3_bind_text(insert, 6, record.sessionID, -1, transient) == SQLITE_OK,
              sqlite3_step(insert) == SQLITE_DONE else { failed = true; return }
    }

    func remove(file: Int64) {
        if sqlite3_exec(db, "DELETE FROM usage WHERE file=\(file)", nil, nil, nil) != SQLITE_OK {
            failed = true
        }
        if sqlite3_changes(db) > 0 { cached = nil }
    }

    private func totals() -> SessionHistory {
        if let cached { return cached }
        var result = SessionHistory()
        let sql = """
            SELECT day,total,session FROM (
                SELECT day,total,session,row_number() OVER (PARTITION BY key ORDER BY output DESC,file DESC) AS position
                FROM usage
            ) WHERE position=1
            """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            failed = true
            return result
        }
        var code = sqlite3_step(statement)
        while code == SQLITE_ROW {
            result.add(day: Date(timeIntervalSince1970: sqlite3_column_double(statement, 0)),
                       tokens: sqlite3_column_int64(statement, 1),
                       session: String(cString: sqlite3_column_text(statement, 2)))
            code = sqlite3_step(statement)
        }
        if code != SQLITE_DONE { failed = true }
        cached = result
        return result
    }

    // A duplicate may straddle the retention boundary. Count the winner once.
    func resolve(overlapping recent: inout [String: ClaudeUsageRecord]) -> SessionHistory {
        var history = totals()
        recentOnly.formIntersection(recent.keys)
        guard !history.days.isEmpty else { return history }
        for (key, record) in recent where !recentOnly.contains(key) {
            defer { sqlite3_reset(lookup) }
            guard sqlite3_bind_text(lookup, 1, key, -1, transient) == SQLITE_OK else {
                failed = true
                break
            }
            let code = sqlite3_step(lookup)
            if code == SQLITE_DONE {
                recentOnly.insert(key)
                continue
            }
            guard code == SQLITE_ROW else { failed = true; break }
            if sqlite3_column_int64(lookup, 2) > record.output {
                recent[key] = nil
            } else {
                history.add(day: Date(timeIntervalSince1970: sqlite3_column_double(lookup, 0)),
                            tokens: -sqlite3_column_int64(lookup, 1),
                            session: String(cString: sqlite3_column_text(lookup, 3)), count: -1)
            }
        }
        return history
    }
}
