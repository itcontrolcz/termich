import AppKit
import SwiftUI
import SQLCipher

final class CommandHistory: ObservableObject {
    private static let mcDirectory = try! NSRegularExpression(pattern: #"^cd\s+\"(?:`(?:/usr/bin/)?printf\s+'%b'\s+'(?=[^'\r\n]*\\0[0-7]{3})[^'\r\n]*'`|\$\((?:/usr/bin/)?printf\s+'%b'\s+'(?=[^'\r\n]*\\0[0-7]{3})[^'\r\n]*'\))\"\s*$"#)
    static func isUserCommand(_ command: String) -> Bool {
        if command.contains("termich-history;") { return false }
        if command.hasPrefix("cd "), mcDirectory.firstMatch(in: command, range: NSRange(command.startIndex..., in: command)) != nil { return false }
        if command.hasPrefix("set echo_style="), command.contains("alias precmd"), command.contains("mc.pipe."), command.contains("kill -STOP") { return false }
        return true
    }
    static let shared: CommandHistory = {
        if (CommandLine.arguments.contains("--self-test") || CommandLine.arguments.contains("--interrupt-check")) {
            let id = UUID().uuidString
            return CommandHistory(url: FileManager.default.temporaryDirectory.appendingPathComponent("termich-isolated-history-" + id + ".sqlite"), preferences: UserDefaults(suiteName: "TermichHistoryChecks." + id)!, keyProvider: { Data(repeating: 0x42, count: 32) })
        }
        return CommandHistory()
    }()
    @Published var enabled: Bool {
        didSet { preferences.set(enabled, forKey: "commandHistoryEnabled") }
    }
    @Published private(set) var error: String?
    @Published private(set) var revision = 0
    @Published private(set) var encrypted = false
    @Published private(set) var busy = true
    private let preferences: UserDefaults
    private let queue = DispatchQueue(label: "cz.itcontrol.termich.history", qos: .userInitiated)
    private let backend: HistoryDatabase
    private var storageReady = false
    struct Entry: Identifiable {
        let id: Int64
        let command: String
        let target: String
        let date: Date
    }
    init(url: URL? = nil, preferences: UserDefaults = .standard, keyProvider: @escaping () throws -> Data = HistoryKeychain.key) {
        self.preferences = preferences
        enabled = preferences.object(forKey: "commandHistoryEnabled") as? Bool ?? true
        let path = url ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Termich/command-history.sqlite")
        backend = HistoryDatabase(url: path, keyProvider: keyProvider)
        queue.async { [self] in
            do {
                try backend.open()
                storageReady = true
                let encrypted = backend.encrypted
                DispatchQueue.main.async { self.encrypted = encrypted; self.busy = false; self.revision += 1 }
            } catch { failure(error) }
        }
    }
    private func failure(_ error: Error) {
        DispatchQueue.main.async { self.error = error.localizedDescription; self.busy = false }
    }
    // Deliberately conservative: read echoed/accepted command lines, never raw keystrokes.
    static func command(in line: String) -> String? { command(in: line, allowSimplePrompt: false) }
    static func command(in line: String, allowSimplePrompt: Bool) -> String? {
        if allowSimplePrompt { return TerminalCompletion.draft(line, allowSimplePrompt: true) }
        guard line.utf8.count <= 16_384,
              let regex = try? NSRegularExpression(pattern: #"^(?:\[[^\]\r\n]*[A-Za-z0-9_.-]+@[^\]\r\n]+\]|[A-Za-z0-9_.-]+@[^\s]+(?:\s+[^#$%❯>\r\n]*)?)\s*[#$%❯>] (.*)$"#),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let range = Range(match.range(at: 1), in: line) else { return nil }
        let raw = String(line[range])
        guard !raw.isEmpty, !raw.first!.isWhitespace, !raw.contains("\0") else { return nil }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    func suggestions(_ prefix: String, target: String, completion: @escaping ([Entry]) -> Void) {
        guard enabled, !busy, error == nil else { completion([]); return }
        queue.async { [self] in
            let rows = (try? backend.suggestions(prefix, target: target)) ?? []
            DispatchQueue.main.async { completion(rows) }
        }
    }
    func record(_ command: String, connection: Connection) {
        guard enabled, error == nil, !command.isEmpty, command.utf8.count <= 16_384, Self.isUserCommand(command) else { return }
        let target = connection.id
        queue.async { [self] in
            guard storageReady else { return }
            do {
                try backend.record(command, target: target)
                DispatchQueue.main.async { self.revision += 1 }
            } catch { failure(error) }
        }
    }
    // Synchronous access is reserved for checks; the browser always uses loadPage.
    func search(_ query: String, connection: Connection?, limit: Int) -> [Entry] {
        queue.sync { (try? backend.page(query, target: connection?.id, before: nil, limit: limit)) ?? [] }
    }
    @discardableResult
    func loadPage(_ query: String, target: String?, before: Int64?, commandsOnly: Bool = false, completion: @escaping (Result<[Entry], Error>) -> Void) -> DispatchWorkItem {
        let item = DispatchWorkItem { [self] in
            let result = Result { try backend.page(query, target: target, before: before, limit: 201, commandsOnly: commandsOnly) }
            DispatchQueue.main.async { completion(result) }
        }
        queue.async(execute: item)
        return item
    }
    func export(_ query: String, target: String?, to url: URL, completion: @escaping (Result<Int, Error>) -> Void) {
        queue.async { [self] in
            let result = Result { try backend.export(query, target: target, to: url) }
            DispatchQueue.main.async { completion(result) }
        }
    }
    func setEncryption(_ value: Bool) {
        guard !busy, value != encrypted else { return }
        busy = true
        queue.async { [self] in
            storageReady = false
            do {
                try backend.setEncryption(value)
                storageReady = true
                let encrypted = backend.encrypted
                DispatchQueue.main.async { self.encrypted = encrypted; self.busy = false; self.error = nil; self.revision += 1 }
            } catch { failure(error) }
        }
    }
    static func matchRanges(in text: String, query: String) -> [Range<String.Index>] {
        guard !query.isEmpty else { return [] }
        var ranges: [Range<String.Index>] = []
        var start = text.startIndex
        while start < text.endIndex,
              let range = text.range(of: query, options: .caseInsensitive, range: start..<text.endIndex) {
            ranges.append(range)
            start = range.upperBound
        }
        return ranges
    }
    func clear() {
        guard !busy else { return }
        busy = true
        queue.async { [self] in
            do {
                try backend.clear()
                DispatchQueue.main.async { self.busy = false; self.revision += 1 }
            } catch { failure(error) }
        }
    }
}
struct CommandHistorySettings: View {
    @ObservedObject var history = CommandHistory.shared
    var body: some View {
        Toggle("Ukládat rozpoznané příkazy do místní historie", isOn: $history.enabled)
        Text("Ukládají se viditelné příkazy včetně argumentů. Příkaz s mezerou na začátku se neuloží. Historie serveru se nemění.")
            .font(.caption).foregroundStyle(.secondary)
        Toggle("Šifrovat místní historii", isOn: Binding(get: { history.encrypted }, set: { history.setEncryption($0) }))
            .disabled(history.busy)
        Text("Šifruje příkazy i vyhledávací index. Klíč je uložen v Klíčence. Hledání může být pomalejší. Přepnutí převede existující historii.")
            .font(.caption).foregroundStyle(.secondary)
        if !history.encrypted {
            Text("Nešifrovaná historie může obsahovat hesla uvedená v příkazech. Přístupová práva souboru její obsah nešifrují.")
                .font(.caption).foregroundStyle(.secondary)
        }
        if history.busy { ProgressView("Připravuji historii…").controlSize(.small) }
        if let error = history.error { Text(error).foregroundStyle(.red) }
    }
}
struct CommandHistoryTab: View {
    @ObservedObject var store: Store
    @Environment(\.applicationTheme) private var theme
    var body: some View {
        HStack(spacing: 0) {
            Button { store.openCommandHistory() } label: {
                Label("Historie příkazů", systemImage: "clock.arrow.circlepath")
                    .font(.system(size: 13, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 14)
                    .frame(height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button { store.closeCommandHistory() } label: {
                Image(systemName: "xmark").font(.system(size: 10))
                    .frame(width: 36, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Zavřít historii")
        }
        .background(RoundedRectangle(cornerRadius: 8).fill(store.showCommandHistory ? theme.accentColor.opacity(0.10) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(store.showCommandHistory ? theme.accentColor.opacity(0.20) : .clear))
    }
}

struct HistoryCommandText: View {
    let value: String
    let query: String
    @Environment(\.applicationTheme) private var theme
    var highlighted: AttributedString {
        var result = AttributedString(value)
        for range in CommandHistory.matchRanges(in: value, query: query) {
            if let lower = AttributedString.Index(range.lowerBound, within: result),
               let upper = AttributedString.Index(range.upperBound, within: result) {
                result[lower..<upper].backgroundColor = themeColor(theme.selection)
                result[lower..<upper].foregroundColor = theme.accentColor
                result[lower..<upper].font = .system(size: 14, weight: .bold, design: .monospaced)
            }
        }
        return result
    }
    var body: some View {
        Text(highlighted).font(.system(size: 14, design: .monospaced))
            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CommandHistoryView: View {
    @ObservedObject var store: Store
    @ObservedObject private var history: CommandHistory
    @Environment(\.applicationTheme) private var theme
    @ObservedObject private var browser: HistoryResults
    @ViewState private var confirmClear = false
    @ViewState private var exporting = false
    @ViewState private var exportMessage: String?
    private func exportHistory() {
        let query = store.historyQuery
        let target = store.historyAllConnections ? nil : (store.active?.connection.id ?? "")
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "termich-history.txt"
        panel.title = tr("Exportovat výsledky do TXT")
        panel.message = tr("Export je prostý text bez šifrování.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        exporting = true
        history.export(query, target: target, to: url) { result in
            exporting = false
            switch result {
            case .success(let count): exportMessage = String(format: tr("Exportováno %d záznamů."), count)
            case .failure(let error): exportMessage = error.localizedDescription
            }
        }
    }
    init(store: Store) { self.store = store; self.browser = store.historyResults; self.history = store.commandHistory }
    private var entries: [CommandHistory.Entry] { browser.entries }
    private func reload() {
        browser.reload(query: store.historyQuery, target: store.historyAllConnections ? nil : (store.active?.connection.id ?? ""))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                Label("Historie příkazů", systemImage: "clock.arrow.circlepath").font(.headline)
                Spacer()
                if exporting { ProgressView().controlSize(.small) }
                Button("Exportovat TXT…") { exportHistory() }
                    .disabled(exporting || history.busy)
                    .help("Exportovat všechny záznamy odpovídající hledání a vybranému spojení.")
                Toggle("Všechna spojení", isOn: $store.historyAllConnections).toggleStyle(.checkbox)
                Button { store.closeCommandHistory() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).help("Zavřít historii")
            }.padding(16).background(theme.sidebarColor)
            if !store.historyAllConnections {
                Text(store.active?.connection.detail ?? tr("Žádné aktivní spojení"))
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 18).padding(.vertical, 8)
            }
            if let error = history.error ?? browser.error { Text(error).foregroundStyle(.red).padding(18) }
            if history.busy || browser.loading { ProgressView("Vyhledávám…").controlSize(.small).padding(.horizontal, 18).padding(.vertical, 8) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if entries.isEmpty {
                        Text(store.historyQuery.isEmpty ? tr("Historie je zatím prázdná.") : tr("Žádné odpovídající příkazy."))
                            .foregroundStyle(.secondary).padding(24)
                    }
                    ForEach(entries) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .top, spacing: 8) {
                                HistoryCommandText(value: entry.command, query: store.historyQuery)
                                Button {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(entry.command, forType: .string)
                                } label: { Image(systemName: "doc.on.doc").frame(width: 22, height: 20) }
                                    .buttonStyle(.borderless).help("Kopírovat příkaz do schránky").accessibilityLabel("Kopírovat")
                                Button {
                                    guard let session = store.active else { return }
                                    let terminal = session.terminal
                                    terminal.send(txt: terminal.getTerminal().bracketedPasteMode ? "\u{1b}[200~" + entry.command + "\u{1b}[201~" : entry.command)
                                    store.select(session.id)
                                } label: { Image(systemName: "arrow.turn.down.left").frame(width: 22, height: 20) }
                                    .buttonStyle(.borderless).disabled(store.active == nil)
                                    .help("Vložit příkaz bez spuštění. Spusťte jej Enterem.").accessibilityLabel("Vložit do terminálu")
                            }
                            HStack(spacing: 10) {
                                Text(entry.target).textSelection(.enabled)
                                Text(entry.date, style: .date)
                                Text(entry.date, style: .time)
                            }.font(.system(size: 10)).foregroundStyle(.secondary)
                        }.padding(.horizontal, 14).padding(.vertical, 4)
                        Rectangle().fill(theme.foregroundColor.opacity(0.08)).frame(height: 1)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                Text(String(format: tr("%d příkazů"), entries.count)).font(.caption).foregroundStyle(.secondary)
                Button("Novější") { browser.newer() }.disabled(!browser.hasNewer || browser.loading)
                Button("Starší") { browser.older() }.disabled(!browser.hasOlder || browser.loading)
                Spacer()
                Image(systemName: history.encrypted ? "lock.fill" : "lock.open").help(history.encrypted ? tr("Historie je šifrovaná") : tr("Historie není šifrovaná"))
                Button("Smazat celou historii…", role: .destructive) { confirmClear = true }.disabled(history.busy)
            }.padding(14).background(theme.sidebarColor)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear { reload() }
            .onChange(of: store.historyQuery) { _ in reload() }
            .onChange(of: store.historyAllConnections) { _ in reload() }
            .onChange(of: store.activeID) { _ in if !store.historyAllConnections { reload() } }
            .onChange(of: history.revision) { _ in browser.refresh() }
            .alert("Export historie", isPresented: Binding(get: { exportMessage != nil }, set: { if !$0 { exportMessage = nil } })) {
                Button("OK") { exportMessage = nil }
            } message: { Text(exportMessage ?? "") }
            .alert("Smazat místní historii příkazů?", isPresented: $confirmClear) {
                Button("Smazat", role: .destructive) { history.clear() }
                Button("Zrušit", role: .cancel) {}
            }
    }
}
