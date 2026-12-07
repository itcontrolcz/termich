import AppKit
import SwiftUI
import SQLite3

final class CommandHistory: ObservableObject {
    static let shared = CommandHistory()
    @Published var enabled: Bool {
        didSet { preferences.set(enabled, forKey: "commandHistoryEnabled") }
    }
    @Published private(set) var error: String?
    @Published private(set) var revision = 0
    private let preferences: UserDefaults
    private var database: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    struct Entry: Identifiable {
        let id: Int64
        let command: String
        let target: String
        let date: Date
    }
    init(url: URL? = nil, preferences: UserDefaults = .standard) {
        self.preferences = preferences
        enabled = preferences.object(forKey: "commandHistoryEnabled") as? Bool ?? true
        do {
            let path = url ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Termich/command-history.sqlite")
            try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard sqlite3_open_v2(path.path, &database, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else { throw CocoaError(.fileWriteUnknown) }
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
            guard sqlite3_exec(database, "CREATE TABLE IF NOT EXISTS commands (id INTEGER PRIMARY KEY, target TEXT NOT NULL, command TEXT NOT NULL, time REAL NOT NULL); CREATE INDEX IF NOT EXISTS target_time ON commands(target,id);", nil, nil, nil) == SQLITE_OK else { throw CocoaError(.fileWriteUnknown) }
        } catch { self.error = error.localizedDescription }
    }
    deinit { sqlite3_close(database) }
    // Deliberately conservative: read echoed/accepted command lines, never raw keystrokes.
    static func command(in line: String) -> String? {
        guard line.utf8.count <= 16_384,
              let regex = try? NSRegularExpression(pattern: #"^(?:\[[^\]\r\n]*[A-Za-z0-9_.-]+@[^\]\r\n]+\]|[A-Za-z0-9_.-]+@[^\s]+(?:\s+[^#$%❯>\r\n]*)?)\s*[#$%❯>] (.*)$"#),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let range = Range(match.range(at: 1), in: line) else { return nil }
        let raw = String(line[range])
        guard !raw.isEmpty, !raw.first!.isWhitespace, !raw.contains("\0") else { return nil }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    func record(_ command: String, connection: Connection) {
        guard enabled, error == nil, !command.isEmpty, command.utf8.count <= 16_384 else { return }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "INSERT INTO commands(target,command,time) VALUES(?,?,?)", -1, &statement, nil) == SQLITE_OK else { error = tr("Historii nelze uložit."); return }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, connection.id, -1, transient)
        sqlite3_bind_text(statement, 2, command, -1, transient)
        sqlite3_bind_double(statement, 3, Date().timeIntervalSince1970)
        if sqlite3_step(statement) != SQLITE_DONE { error = tr("Historii nelze uložit.") }
        else { revision += 1 }
    }
    func search(_ query: String, connection: Connection?, limit: Int) -> [Entry] {
        var statement: OpaquePointer?
        let sql = "SELECT id,command,target,time FROM commands WHERE (? IS NULL OR target=?) AND (instr(lower(command),lower(?))>0 OR instr(lower(target),lower(?))>0) ORDER BY id DESC LIMIT ?"
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        if let connection {
            sqlite3_bind_text(statement, 1, connection.id, -1, transient); sqlite3_bind_text(statement, 2, connection.id, -1, transient)
        } else { sqlite3_bind_null(statement, 1); sqlite3_bind_null(statement, 2) }
        sqlite3_bind_text(statement, 3, query, -1, transient); sqlite3_bind_text(statement, 4, query, -1, transient)
        sqlite3_bind_int(statement, 5, Int32(min(max(limit, 1), Int(Int32.max))))
        var result: [Entry] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(.init(id: sqlite3_column_int64(statement, 0), command: String(cString: sqlite3_column_text(statement, 1)), target: String(cString: sqlite3_column_text(statement, 2)), date: Date(timeIntervalSince1970: sqlite3_column_double(statement, 3))))
        }
        return result
    }
    func clear() {
        if sqlite3_exec(database, "DELETE FROM commands; VACUUM;", nil, nil, nil) != SQLITE_OK { error = tr("Historii nelze smazat.") }
        else { revision += 1 }
    }
}
struct CommandHistorySettings: View {
    @ObservedObject private var history = CommandHistory.shared
    var body: some View {
        Toggle("Ukládat rozpoznané příkazy do místní historie", isOn: $history.enabled)
        Text("Ukládají se viditelné příkazy včetně argumentů. Příkaz s mezerou na začátku se neuloží. Historie serveru se nemění.")
            .font(.caption).foregroundStyle(.secondary)
        if let error = history.error { Text(error).foregroundStyle(.red) }
    }
}
struct CommandHistoryView: View {
    @ObservedObject var store: Store
    @ObservedObject private var history = CommandHistory.shared
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var allConnections = false
    @State private var limit = 200
    @State private var confirmClear = false
    @State private var revision = 0
    var entries: [CommandHistory.Entry] {
        let _ = revision
        return history.search(query, connection: allConnections ? nil : store.active?.connection, limit: limit)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text("Historie příkazů").font(.title2.bold()); Spacer(); Button("Hotovo") { dismiss() }.keyboardShortcut(.cancelAction) }
            TextField("Hledat příkaz nebo spojení…", text: $query).textFieldStyle(.roundedBorder)
            Toggle("Všechna spojení", isOn: $allConnections)
            CommandHistorySettings()
            List(entries) { entry in
                VStack(alignment: .leading, spacing: 6) {
                    Text(entry.command).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                    HStack {
                        Text(entry.target).font(.caption).foregroundStyle(.secondary)
                        Text(entry.date, style: .date).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Kopírovat") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(entry.command, forType: .string) }.help("Kopírovat příkaz do schránky")
                        Button("Vložit do terminálu") {
                            guard let terminal = store.active?.terminal else { return }
                            terminal.send(txt: terminal.getTerminal().bracketedPasteMode ? "\u{1b}[200~" + entry.command + "\u{1b}[201~" : entry.command)
                            dismiss(); store.focusTerminal()
                        }.disabled(store.active == nil).help("Vložit příkaz bez spuštění. Spusťte jej Enterem.")
                    }
                }.padding(.vertical, 5)
            }
            HStack {
                Button("Smazat celou historii…", role: .destructive) { confirmClear = true }
                Spacer()
                if entries.count == limit { Button("Zobrazit další") { limit += 200 } }
            }
            Text("Historie se ukládá od zapnutí v Termichu. Nejde o import staré historie serveru. Nerozpoznané prompty a celoobrazovkové programy se přeskočí.").font(.caption).foregroundStyle(.secondary)
        }.padding(24).frame(width: 780, height: 560)
            .onChange(of: query) { _ in limit = 200 }
            .alert("Smazat místní historii příkazů?", isPresented: $confirmClear) {
                Button("Smazat", role: .destructive) { history.clear(); revision += 1 }
                Button("Zrušit", role: .cancel) {}
            }
    }
}
