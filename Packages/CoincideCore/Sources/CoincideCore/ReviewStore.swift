import Foundation
import SQLite3

/// The extension and scanner may see the same message concurrently. A unique key and a
/// transaction keep list counts independent of the order in which those two arrive.
public final class ReviewStore {
    private let db: OpaquePointer

    public init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent("mail-review.sqlite").path
        var handle: OpaquePointer?
        guard sqlite3_open(path, &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw StoreError()
        }
        db = handle
        sqlite3_busy_timeout(db, 500)
        try execute("PRAGMA journal_mode=WAL")
        try execute("PRAGMA secure_delete=ON")
        try execute("CREATE TABLE IF NOT EXISTS seen (key TEXT PRIMARY KEY, checked INTEGER, applied TEXT)")
        try execute("CREATE TABLE IF NOT EXISTS lists (id TEXT PRIMARY KEY, latest TEXT, protected INTEGER DEFAULT 0)")
        try execute("CREATE TABLE IF NOT EXISTS deliveries (key TEXT PRIMARY KEY, list TEXT, received REAL)")
        try execute("CREATE INDEX IF NOT EXISTS byList ON deliveries(list, received)")
        try execute("CREATE TABLE IF NOT EXISTS attempts (list TEXT, at REAL, result TEXT, accepted INTEGER)")
        try execute("CREATE INDEX IF NOT EXISTS byAttempt ON attempts(list, at)")
    }

    deinit { sqlite3_close(db) }

    private struct StoreError: LocalizedError {
        var errorDescription: String? { "Could not read or save the local scan and subscription records. Check disk space and try again." }
    }

    private func execute(_ sql: String, _ values: [String] = [], row: (OpaquePointer) throws -> Void = { _ in }) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw StoreError() }
        defer { sqlite3_finalize(statement) }
        for (index, text) in values.enumerated() {
            guard sqlite3_bind_text(statement, Int32(index + 1), text, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK
            else { throw StoreError() }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: try row(statement)
            case SQLITE_DONE: return
            default: throw StoreError()
            }
        }
    }

    private func transaction(_ work: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            try work()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    public func checked(_ key: String) throws -> Bool {
        var found = false
        try execute("SELECT 1 FROM seen WHERE key=? AND checked=1", [key]) { _ in found = true }
        return found
    }

    public func record(_ mail: EmailMessage, key: String, received: Date, verdict: VerdictKind?) throws {
        let list = MailingList(mail: mail, received: received, verdict: verdict)
        guard list != nil || verdict != nil else { return }
        try transaction {
            if verdict != nil {
                try execute("INSERT INTO seen(key, checked) VALUES (?,1) ON CONFLICT(key) DO UPDATE SET checked=1", [key])
            }
            guard let list else { return }
            let timestamp = String(received.timeIntervalSince1970)
            try execute("INSERT OR IGNORE INTO deliveries VALUES (?,?,?)", [key, list.id, timestamp])
            // A later recheck can disqualify a previously available one-click link.
            if sqlite3_changes(db) == 0 {
                guard verdict == .phishing || verdict == .scam else { return }
                let replacement = String(decoding: try JSONEncoder().encode(list), as: UTF8.self)
                try execute("UPDATE lists SET latest=? WHERE id=? AND json_extract(latest, '$.messageID')=?",
                            [replacement, list.id, list.messageID])
                return
            }
            let encoded = String(decoding: try JSONEncoder().encode(list), as: UTF8.self)
            try execute("""
                INSERT INTO lists(id,latest) VALUES (?,?) ON CONFLICT(id) DO UPDATE SET latest=excluded.latest
                WHERE CAST(? AS REAL) >= (SELECT MAX(received) FROM deliveries WHERE list=?)
                """, [list.id, encoded, timestamp, list.id])
        }
    }

    /// Claim before talking to Mail. A timeout is ambiguous, so never retry the same change blindly.
    public func claim(_ action: ActionTaken, for key: String) throws -> Bool {
        guard action == .movedToJunk || action == .flagged else { return false }
        try execute("UPDATE seen SET applied=? WHERE key=? AND (applied IS NULL OR (applied='flagged' AND ?='movedToJunk'))",
                    [action.rawValue, key, action.rawValue])
        return sqlite3_changes(db) == 1
    }

    public func subscriptions() throws -> [MailingList] {
        try subscriptions(id: nil)
    }

    private func subscriptions(id: String?) throws -> [MailingList] {
        var result = [MailingList]()
        try execute("""
            SELECT l.latest, l.protected, COUNT(*), MIN(d.received), a.at, a.result, a.accepted
            FROM lists l JOIN deliveries d ON l.id=d.list
            LEFT JOIN attempts a ON a.rowid=(SELECT rowid FROM attempts WHERE list=l.id ORDER BY at DESC,rowid DESC LIMIT 1)
            \(id == nil ? "" : "WHERE l.id=?")
            GROUP BY l.id ORDER BY MAX(d.received) DESC
            """, id.map { [$0] } ?? []) { row in
            let raw = String(cString: sqlite3_column_text(row, 0))
            var list = try JSONDecoder().decode(MailingList.self, from: Data(raw.utf8))
            list.protected = sqlite3_column_int(row, 1) != 0
            list.count = Int(sqlite3_column_int64(row, 2))
            list.firstSeen = Date(timeIntervalSince1970: sqlite3_column_double(row, 3))
            if let text = sqlite3_column_text(row, 5) {
                list.lastAttempt = .init(date: Date(timeIntervalSince1970: sqlite3_column_double(row, 4)),
                                         outcome: String(cString: text), accepted: sqlite3_column_int(row, 6) != 0)
            }
            result.append(list)
        }
        return result
    }

    public func protect(_ id: String, _ protected: Bool) throws {
        try execute("UPDATE lists SET protected=? WHERE id=?", [protected ? "1" : "0", id])
    }

    public func attempts(for id: String) throws -> [MailingList.Attempt] {
        var result = [MailingList.Attempt]()
        try execute("SELECT at,result,accepted FROM attempts WHERE list=? ORDER BY at DESC,rowid DESC", [id]) { row in
            result.append(.init(date: Date(timeIntervalSince1970: sqlite3_column_double(row, 0)),
                                outcome: String(cString: sqlite3_column_text(row, 1)), accepted: sqlite3_column_int(row, 2) != 0))
        }
        return result
    }

    public func beginRequest(_ list: MailingList) throws -> Bool {
        var claimed = false
        try transaction {
            guard list.canRequest, try subscriptions(id: list.id).first == list else { return }
            try log(list.id, result: "Pending", accepted: false)
            claimed = true
        }
        return claimed
    }

    public func log(_ id: String, result: String, accepted: Bool) throws {
        try execute("INSERT INTO attempts VALUES (?,?,?,?)", [id, String(Date().timeIntervalSince1970), result, accepted ? "1" : "0"])
    }

    public func clear() throws {
        try transaction {
            for table in ["seen", "lists", "deliveries", "attempts"] { try execute("DELETE FROM \(table)") }
        }
    }
}
