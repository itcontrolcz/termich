import Foundation
import Security
import SQLCipher

enum HistoryKeychain {
    static func key() throws -> Data {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "cz.itcontrol.termich.history",
            kSecAttrAccount as String: "database-key"]
        var read = query
        read[kSecReturnData as String] = true
        read[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(read as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 { return data }
        guard status == errSecItemNotFound else { throw CocoaError(.fileReadNoPermission) }
        var key = Data(count: 32)
        let random = key.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }
        guard random == errSecSuccess else { throw CocoaError(.fileWriteUnknown) }
        var create = query
        create[kSecValueData as String] = key
        create[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(create as CFDictionary, nil) == errSecSuccess else { throw CocoaError(.fileWriteNoPermission) }
        return key
    }
}

// Used only on CommandHistory's serial worker queue. No database scans run on the UI thread.
final class HistoryDatabase {
    let url: URL
    let keyProvider: () throws -> Data
    private(set) var encrypted = false
    private var db: OpaquePointer?
    private var loadedKey: Data?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    private final class CachedPage: NSObject {
        let entries: [CommandHistory.Entry]
        init(_ entries: [CommandHistory.Entry]) { self.entries = entries }
    }
    private let cache = NSCache<NSString, CachedPage>()
    init(url: URL, keyProvider: @escaping () throws -> Data) {
        self.url = url; self.keyProvider = keyProvider
        cache.countLimit = 32; cache.totalCostLimit = 8 * 1024 * 1024
    }
    deinit { sqlite3_close(db) }
    static func folded(_ text: String) -> String {
        text.folding(options: .caseInsensitive, locale: Locale(identifier: "en_US_POSIX"))
    }
    private func encryptionKey() throws -> Data {
        if let loadedKey { return loadedKey }
        let key = try keyProvider()
        guard key.count == 32 else { throw CocoaError(.fileReadNoPermission) }
        loadedKey = key
        return key
    }
    private func keyText(_ key: Data) -> String { "x'" + key.map { String(format: "%02x", $0) }.joined() + "'" }
    private func connection(at path: URL, encrypted: Bool) throws -> OpaquePointer {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(path.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let handle else { sqlite3_close(handle); throw CocoaError(.fileReadUnknown) }
        do {
            if encrypted {
                let key = try encryptionKey()
                let raw = keyText(key)
                guard sqlite3_key(handle, raw, Int32(raw.utf8.count)) == SQLITE_OK else { throw CocoaError(.fileReadNoPermission) }
            }
            guard sqlite3_exec(handle, "SELECT count(*) FROM sqlite_master", nil, nil, nil) == SQLITE_OK else { throw CocoaError(.fileReadCorruptFile) }
            sqlite3_busy_timeout(handle, 3000)
            guard sqlite3_create_function_v2(handle, "termich_user_command", 1, SQLITE_UTF8 | SQLITE_DETERMINISTIC, nil, { context, count, values in
                guard count == 1, let values, let value = sqlite3_value_text(values[0]) else { sqlite3_result_int(context, 0); return }
                sqlite3_result_int(context, CommandHistory.isUserCommand(String(cString: value)) ? 1 : 0)
            }, nil, nil, nil) == SQLITE_OK else { throw CocoaError(.fileReadUnknown) }
            return handle
        } catch { sqlite3_close(handle); throw error }
    }
    func suggestions(_ prefix: String, target: String) throws -> [CommandHistory.Entry] {
        let folded = Self.folded(prefix)
        return try entries(sql: "SELECT c.id,c.command,c.target,c.time FROM commands c WHERE termich_user_command(c.command)=1 AND c.command_folded>=? AND c.command_folded<? AND c.target=? AND NOT EXISTS (SELECT 1 FROM commands newer WHERE newer.target=c.target AND newer.command=c.command AND newer.id>c.id) ORDER BY c.id DESC LIMIT 40",
                           values: [folded, folded + "\u{10ffff}", target])
    }
    func open() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let file = try? FileHandle(forReadingFrom: url) {
            let header = try file.read(upToCount: 16) ?? Data(); try file.close()
            encrypted = !header.isEmpty && header != Data("SQLite format 3\0".utf8)
        }
        db = try connection(at: url, encrypted: encrypted)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        // Keep temporary sorting/index data in memory, and bound SQLite's page cache to 8 MiB.
        try execute("PRAGMA temp_store=MEMORY; PRAGMA cache_size=-8192; PRAGMA secure_delete=ON; PRAGMA journal_mode=DELETE;")
        try execute("CREATE TABLE IF NOT EXISTS commands (id INTEGER PRIMARY KEY,target TEXT NOT NULL,command TEXT NOT NULL,time REAL NOT NULL); CREATE INDEX IF NOT EXISTS target_time ON commands(target,id);")
        if scalar("SELECT count(*) FROM pragma_table_info('commands') WHERE name='command_folded'") == 0 {
            try execute("BEGIN IMMEDIATE; ALTER TABLE commands ADD COLUMN command_folded TEXT NOT NULL DEFAULT ''; ALTER TABLE commands ADD COLUMN target_folded TEXT NOT NULL DEFAULT '';")
            do {
                var cursor: Int64 = 0
                while true {
                    let rows = try entries(sql: "SELECT id,command,target,time FROM commands WHERE id>? ORDER BY id LIMIT 500", values: [String(cursor)])
                    if rows.isEmpty { break }
                    for row in rows {
                        try execute("UPDATE commands SET command_folded=?,target_folded=? WHERE id=?", values: [Self.folded(row.command), Self.folded(row.target), String(row.id)])
                    }
                    cursor = rows.last!.id
                }
                try execute("COMMIT")
            } catch { try? execute("ROLLBACK"); throw error }
        }
        let needsIndex = scalar("SELECT count(*) FROM sqlite_master WHERE name='command_index'") == 0
        try execute("CREATE VIRTUAL TABLE IF NOT EXISTS command_index USING fts5(command_folded,target_folded,content='commands',content_rowid='id',tokenize='trigram',detail='none');")
        try execute("""
        CREATE TRIGGER IF NOT EXISTS command_insert AFTER INSERT ON commands BEGIN
          INSERT INTO command_index(rowid,command_folded,target_folded) VALUES(new.id,new.command_folded,new.target_folded); END;
        CREATE TRIGGER IF NOT EXISTS command_delete AFTER DELETE ON commands BEGIN
          INSERT INTO command_index(command_index,rowid,command_folded,target_folded) VALUES('delete',old.id,old.command_folded,old.target_folded); END;
        CREATE TRIGGER IF NOT EXISTS command_update AFTER UPDATE ON commands BEGIN
          INSERT INTO command_index(command_index,rowid,command_folded,target_folded) VALUES('delete',old.id,old.command_folded,old.target_folded);
          INSERT INTO command_index(rowid,command_folded,target_folded) VALUES(new.id,new.command_folded,new.target_folded); END;
        """)
        if needsIndex { try execute("INSERT INTO command_index(command_index) VALUES('rebuild')") }
        try execute("CREATE INDEX IF NOT EXISTS command_prefix ON commands(command_folded)")
        try execute("CREATE INDEX IF NOT EXISTS command_identity ON commands(target,command,id)")
        try execute("CREATE INDEX IF NOT EXISTS command_pending ON commands(id) WHERE command_folded=''")
        // Repair rows written by an older running build before the new schema was adopted.
        var cursor: Int64 = 0
        while true {
            let rows = try entries(sql: "SELECT id,command,target,time FROM commands WHERE id>? AND command_folded='' ORDER BY id LIMIT 500", values: [String(cursor)])
            if rows.isEmpty { break }
            try execute("BEGIN IMMEDIATE")
            do {
                for row in rows {
                    try execute("UPDATE commands SET command_folded=?,target_folded=? WHERE id=?", values: [Self.folded(row.command), Self.folded(row.target), String(row.id)])
                }
                try execute("COMMIT")
            } catch { try? execute("ROLLBACK"); throw error }
            cursor = rows.last!.id
        }
    }
    private func statement(_ sql: String, values: [String?]) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw CocoaError(.fileReadUnknown) }
        for (index, value) in values.enumerated() {
            if let value { sqlite3_bind_text(statement, Int32(index + 1), value, -1, transient) }
            else { sqlite3_bind_null(statement, Int32(index + 1)) }
        }
        return statement
    }
    private func execute(_ sql: String, values: [String?] = []) throws {
        if values.isEmpty {
            guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw CocoaError(.fileWriteUnknown) }
        } else {
            let stmt = try statement(sql, values: values); defer { sqlite3_finalize(stmt) }
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw CocoaError(.fileWriteUnknown) }
        }
    }
    private func scalar(_ sql: String) -> Int64 {
        guard let stmt = try? statement(sql, values: []) else { return -1 }
        defer { sqlite3_finalize(stmt) }
        return sqlite3_step(stmt) == SQLITE_ROW ? sqlite3_column_int64(stmt, 0) : -1
    }
    private func entries(sql: String, values: [String?]) throws -> [CommandHistory.Entry] {
        let stmt = try statement(sql, values: values); defer { sqlite3_finalize(stmt) }
        var result: [CommandHistory.Entry] = []
        var status = sqlite3_step(stmt)
        while status == SQLITE_ROW {
            result.append(.init(id: sqlite3_column_int64(stmt, 0), command: String(cString: sqlite3_column_text(stmt, 1)), target: String(cString: sqlite3_column_text(stmt, 2)), date: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 3))))
            status = sqlite3_step(stmt)
        }
        guard status == SQLITE_DONE else { throw CocoaError(.fileReadUnknown) }
        return result
    }
    func record(_ command: String, target: String) throws {
        guard CommandHistory.isUserCommand(command) else { return }
        try execute("INSERT INTO commands(target,command,time,command_folded,target_folded) VALUES(?,?,?,?,?)", values: [target, command, String(Date().timeIntervalSince1970), Self.folded(command), Self.folded(target)])
        cache.removeAllObjects()
    }
    func page(_ query: String, target: String?, before: Int64?, limit: Int, commandsOnly: Bool = false) throws -> [CommandHistory.Entry] {
        let query = Self.folded(query)
        let limit = min(max(limit, 1), 501)
        let cacheKey = ([query, target.map { "target:" + $0 } ?? "all", before.map(String.init) ?? "", String(limit), commandsOnly ? "commands" : "commands-and-targets"] as NSArray).description as NSString
        if let cached = cache.object(forKey: cacheKey) { return cached.entries }
        let filter = "termich_user_command(c.command)=1 AND " + (target == nil ? "" : "c.target=? AND ") + "c.id<? AND NOT EXISTS (SELECT 1 FROM commands newer WHERE newer.target=c.target AND newer.command=c.command AND newer.id>c.id)"
        let filterValues: [String?] = (target.map { [$0] } ?? []) + [String(before ?? Int64.max), String(limit)]
        let columns = "c.id,c.command,c.target,c.time"
        let rows: [CommandHistory.Entry]
        if query.count >= 3 {
            let glob = "*" + query.map { char -> String in
                switch char { case "[": return "[[]"; case "*": return "[*]"; case "?": return "[?]"; default: return String(char) }
            }.joined() + "*"
            let hits = commandsOnly ? "SELECT rowid FROM command_index WHERE command_folded GLOB ?" : "SELECT rowid FROM command_index WHERE command_folded GLOB ? UNION SELECT rowid FROM command_index WHERE target_folded GLOB ?"
            rows = try entries(sql: "WITH hits AS (\(hits)) SELECT \(columns) FROM commands c JOIN hits ON hits.rowid=c.id WHERE \(filter) ORDER BY c.id DESC LIMIT ?", values: (commandsOnly ? [glob] : [glob, glob]) + filterValues)
        } else {
            let match = commandsOnly ? "instr(c.command_folded,?)>0" : "(instr(c.command_folded,?)>0 OR instr(c.target_folded,?)>0)"
            rows = try entries(sql: "SELECT \(columns) FROM commands c WHERE \(match) AND \(filter) ORDER BY c.id DESC LIMIT ?", values: (commandsOnly ? [query] : [query, query]) + filterValues)
        }
        cache.setObject(CachedPage(rows), forKey: cacheKey, cost: rows.reduce(0) { $0 + $1.command.utf8.count + $1.target.utf8.count + 128 })
        return rows
    }
    // Keyset paging keeps large filtered exports bounded in memory. The serial
    // history worker prevents records changing between pages of this snapshot.
    func export(_ query: String, target: String?, to destination: URL) throws -> Int {
        let temporary = destination.deletingLastPathComponent().appendingPathComponent(".termich-export-" + UUID().uuidString)
        guard FileManager.default.createFile(atPath: temporary.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteUnknown) }
        defer { try? FileManager.default.removeItem(at: temporary) }
        let handle = try FileHandle(forWritingTo: temporary)
        defer { try? handle.close() }
        let format = ISO8601DateFormatter()
        var before: Int64?, count = 0
        while true {
            let rows = try page(query, target: target, before: before, limit: 500)
            guard !rows.isEmpty else { break }
            for row in rows {
                let text = "[" + format.string(from: row.date) + "] " + row.target + "\n" + row.command + "\n\n"
                try handle.write(contentsOf: Data(text.utf8)); count += 1
            }
            before = rows.last!.id
        }
        try handle.synchronize()
        guard rename(temporary.path, destination.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
        return count
    }
    func clear() throws { try execute("DELETE FROM commands; INSERT INTO command_index(command_index) VALUES('rebuild'); VACUUM;"); cache.removeAllObjects() }
    func setEncryption(_ enabled: Bool) throws {
        guard enabled != encrypted else { return }
        let temporary = url.deletingLastPathComponent().appendingPathComponent(".history-convert-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let key = enabled ? keyText(try encryptionKey()) : ""
        let oldCount = scalar("SELECT count(*) FROM commands")
        try execute("ATTACH DATABASE ? AS converted KEY ?", values: [temporary.path, key])
        do {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
            try execute("SELECT sqlcipher_export('converted')")
            try execute("DETACH DATABASE converted")
        } catch { try? execute("DETACH DATABASE converted"); throw error }
        let verify = try connection(at: temporary, encrypted: enabled)
        var stmt: OpaquePointer?
        let prepared = sqlite3_prepare_v2(verify, "SELECT count(*) FROM commands", -1, &stmt, nil)
        let valid = prepared == SQLITE_OK && sqlite3_step(stmt) == SQLITE_ROW && sqlite3_column_int64(stmt, 0) == oldCount
        sqlite3_finalize(stmt)
        var integrity: OpaquePointer?
        let preparedIntegrity = sqlite3_prepare_v2(verify, "PRAGMA integrity_check", -1, &integrity, nil)
        let intact = preparedIntegrity == SQLITE_OK && sqlite3_step(integrity) == SQLITE_ROW && String(cString: sqlite3_column_text(integrity, 0)) == "ok"
        sqlite3_finalize(integrity)
        let indexed = sqlite3_exec(verify, "INSERT INTO command_index(command_index) VALUES('integrity-check')", nil, nil, nil) == SQLITE_OK
        sqlite3_close(verify)
        guard valid && intact && indexed else { throw CocoaError(.fileReadCorruptFile) }
        let file = try FileHandle(forWritingTo: temporary); try file.synchronize(); try file.close()
        sqlite3_close(db); db = nil
        guard rename(temporary.path, url.path) == 0 else {
            db = try connection(at: url, encrypted: encrypted)
            throw CocoaError(.fileWriteUnknown)
        }
        encrypted = enabled
        if !enabled { loadedKey = nil }
        db = try connection(at: url, encrypted: encrypted)
        try execute("PRAGMA temp_store=MEMORY; PRAGMA cache_size=-8192; PRAGMA secure_delete=ON;")
        cache.removeAllObjects()
    }
}
