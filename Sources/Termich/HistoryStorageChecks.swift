import Foundation
import SQLCipher

func checkHistoryStorage(in directory: URL, check: (Bool, String) -> Void) {
    let url = directory.appendingPathComponent("large-history.sqlite")
    let key = Data(repeating: 0x42, count: 32) // Isolated fixture key, never used by the app.
    let secret = "SYNTHETIC_HISTORY_SECRET_76219"
    do {
        var fixture: OpaquePointer?
        guard sqlite3_open(url.path, &fixture) == SQLITE_OK else { throw CocoaError(.fileWriteUnknown) }
        defer { sqlite3_close(fixture) }
        guard sqlite3_exec(fixture, "CREATE TABLE commands(id INTEGER PRIMARY KEY,target TEXT NOT NULL,command TEXT NOT NULL,time REAL NOT NULL); BEGIN;", nil, nil, nil) == SQLITE_OK else { throw CocoaError(.fileWriteUnknown) }
        var insert: OpaquePointer?
        sqlite3_prepare_v2(fixture, "INSERT INTO commands(target,command,time) VALUES('ssh:benchmark.example.test',?,123456)", -1, &insert, nil)
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for index in 0..<30_000 {
            let text = index % 137 == 0 ? "grep Žluťoučký \(secret) /etc/config-\(index)" : "printf row-\(index) /tmp/configuration-\(index)"
            sqlite3_bind_text(insert, 1, text, -1, transient)
            guard sqlite3_step(insert) == SQLITE_DONE else { throw CocoaError(.fileWriteUnknown) }
            sqlite3_reset(insert)
        }
        sqlite3_finalize(insert)
        sqlite3_exec(fixture, "COMMIT", nil, nil, nil)
        sqlite3_close(fixture); fixture = nil
        var database: HistoryDatabase? = HistoryDatabase(url: url, keyProvider: { key })
        try database!.open()
        let started = Date()
        let matches = try database!.page("ŽLUŤOUČKÝ", target: nil, before: nil, limit: 201)
        let seconds = Date().timeIntervalSince(started)
        check(matches.count == 201 && matches.allSatisfy { $0.command.contains("Žluťoučký") },
              "FTS migration indexes 30,000 legacy commands and searches Unicode case-insensitively")
        print("History indexed search, 30,000 rows: \(String(format: "%.4f", seconds)) s")
        let next = try database!.page("ŽLUŤOUČKÝ", target: nil, before: matches[199].id, limit: 201)
        check(next.first!.id < matches[199].id && Set(matches.prefix(200).map(\.id)).isDisjoint(with: Set(next.map(\.id))),
              "History uses stable keyset pagination without duplicate rows")
        try database!.record("literal [*?] café " + secret, target: "ssh:other.example.test")
        let literal = try database!.page("[*?]", target: nil, before: nil, limit: 201)
        let scoped = try database!.page("café", target: "ssh:other.example.test", before: nil, limit: 201)
        check(literal.count == 1 && scoped.count == 1,
              "Trigram history treats glob syntax literally and retains connection filtering")
        let originalIDs = try database!.page(secret, target: nil, before: nil, limit: 201).map(\.id)
        let exportURL = directory.appendingPathComponent("filtered-history.txt")
        let count = try database!.export("configuration", target: "ssh:benchmark.example.test", to: exportURL)
        let exported = try String(contentsOf: exportURL, encoding: .utf8)
        check(count > 20_000 && exported.contains("configuration-29999") && exported.contains("configuration-1\n") && !exported.contains(secret), "Filtered TXT export includes all pages and excludes non-matching commands")
        let emptyCount = try database!.export("no-matching-fixture", target: nil, to: exportURL)
        let emptyData = try Data(contentsOf: exportURL)
        check(emptyCount == 0 && emptyData.isEmpty, "Empty export atomically replaces an existing destination")
        try database!.setEncryption(true)
        let encryptedIDs = try database!.page(secret, target: nil, before: nil, limit: 201).map(\.id)
        check(database!.encrypted && encryptedIDs == originalIDs,
              "Enabling encryption preserves command IDs and the searchable full-text index")
        database = nil
        let bytes = try Data(contentsOf: url)
        check(!bytes.starts(with: Data("SQLite format 3\0".utf8)) && bytes.range(of: Data(secret.utf8)) == nil,
              "Encrypted history and its index do not expose plaintext fixture commands on disk")
        let wrong = HistoryDatabase(url: url, keyProvider: { Data(repeating: 0x11, count: 32) })
        do { try wrong.open(); check(false, "Encrypted history rejects an incorrect key") }
        catch { check(true, "Encrypted history rejects an incorrect key") }
        let locked = HistoryDatabase(url: url, keyProvider: { throw CocoaError(.fileReadNoPermission) })
        do { try locked.open(); check(false, "Unavailable Keychain cannot silently create an unencrypted history") }
        catch { check(true, "Unavailable Keychain cannot silently create an unencrypted history") }
        database = HistoryDatabase(url: url, keyProvider: { key })
        try database!.open()
        check(try database!.page(secret, target: nil, before: nil, limit: 201).map(\.id) == originalIDs,
              "Encrypted commands and full-text index reopen with the original key")
        try database!.setEncryption(false)
        database = nil
        database = HistoryDatabase(url: url, keyProvider: { throw CocoaError(.fileReadNoPermission) })
        try database!.open()
        let decryptedRows = try database!.page(secret, target: nil, before: nil, limit: 201)
        check(!database!.encrypted && decryptedRows.count == originalIDs.count,
              "Disabling encryption safely restores a searchable plaintext database without requiring a key")
        try database!.clear()
        check(try database!.page(secret, target: nil, before: nil, limit: 201).isEmpty,
              "Deleting history also clears full-text results and cached pages")
        check(try Data(contentsOf: url).range(of: Data(secret.utf8)) == nil,
              "Clearing plaintext history rebuilds its index instead of retaining searchable deleted terms")
        let failingHistory = CommandHistory(url: directory.appendingPathComponent("key-denied-history.sqlite"), preferences: UserDefaults(suiteName: "TermichDeniedKey." + UUID().uuidString)!, keyProvider: { throw CocoaError(.fileReadNoPermission) })
        _ = failingHistory.search("", connection: nil, limit: 200)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        let target = Connection(kind: "shell", target: "/bin/zsh")
        failingHistory.record("before-encryption-request", connection: target)
        _ = failingHistory.search("", connection: nil, limit: 200)
        failingHistory.setEncryption(true)
        failingHistory.record("must-not-be-written-plaintext", connection: target)
        let remaining = failingHistory.search("", connection: nil, limit: 200)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check(failingHistory.error != nil && remaining.map(\.command) == ["before-encryption-request"],
              "Denied encryption pauses queued recording instead of falling back to plaintext")
    } catch { check(false, "History storage integration: " + error.localizedDescription) }
}
