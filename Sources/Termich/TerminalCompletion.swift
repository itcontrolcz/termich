import AppKit
import SwiftUI
@_spi(TermichInput) import SwiftTerm

struct CommandSuggestion: Identifiable, Equatable {
    var value: String
    var detail: String
    var id: String { value }
    static func safe(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 2048 && !value.unicodeScalars.contains { $0.value < 32 || $0.value == 127 }
    }
}

final class CompletionCatalog {
    static let shared = CompletionCatalog()
    private let queue = DispatchQueue(label: "cz.itcontrol.termich.completions", qos: .utility)
    private var names: [String] = []
    private var aliases: [String] = []
    private var updated = Date.distantPast
    static let common = ["ssh", "sshd", "ssh-add", "ssh-agent", "ssh-copy-id", "ssh-keygen", "ssh-keyscan", "scp", "sftp", "ls", "cd", "cat", "grep", "find", "pwd", "less", "tail", "head", "nano", "vi", "vim", "mc", "make", "git", "sudo", "printf"]
    static let details = ["ssh": "OpenSSH remote login client", "sshd": "OpenSSH daemon", "ssh-keygen": "OpenSSH key management", "ssh-add": "Add identities to the authentication agent", "ssh-agent": "OpenSSH authentication agent", "ssh-keyscan": "Gather SSH host keys", "scp": "Secure file copy", "sftp": "SSH file transfer"]
    func load(local: Bool, completion: @escaping ([String], [String]) -> Void) {
        queue.async { [self] in
            if local && Date().timeIntervalSince(updated) > 60 {
                var found = Set(Self.common)
                let paths = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init) + ["/bin", "/usr/bin", "/usr/sbin", "/opt/homebrew/bin", "/usr/local/bin"]
                for path in Set(paths) where path.hasPrefix("/") {
                    for name in (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? [] {
                        if CommandSuggestion.safe(name), FileManager.default.isExecutableFile(atPath: path + "/" + name) {
                            var directory: ObjCBool = false
                            if FileManager.default.fileExists(atPath: path + "/" + name, isDirectory: &directory), !directory.boolValue { found.insert(name) }
                        }
                    }
                }
                names = found.sorted()
                var warnings: [String] = []
                let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh/config")
                aliases = SSHConfiguration.files(root: root, warnings: &warnings).flatMap { file in
                    file.text.components(separatedBy: .newlines).flatMap { line -> [String] in
                        let words = SSHConfiguration.words(line)
                        return words.first?.lowercased() == "host" ? words.dropFirst().filter { !$0.contains(where: { "*?!".contains($0) }) && CommandSuggestion.safe($0) } : []
                    }
                }
                updated = Date()
            }
            let commands = local ? names : Self.common.sorted()
            let hosts = local ? aliases : []
            DispatchQueue.main.async { completion(commands, hosts) }
        }
    }
}

final class TerminalCompletion: ObservableObject {
    @Published var rows: [CommandSuggestion] = []
    @Published var selected = 0
    @Published var cursorLine = CGRect.zero
    weak var terminal: TerminalSurface?
    weak var history: CommandHistory?
    var target = ""
    var enabled: () -> Bool = { false }
    var isLocal: () -> Bool = { false }
    private var generation = UUID()
    private var armed = false
    private var previousDraft: String?
    private var cycleBase: String?
    private var inserted = ""
    private var navigated = false
    private var waitingFor: String?
    init(terminal: TerminalSurface) { self.terminal = terminal }
    static func draft(_ line: String) -> String? {
        // Accepted prompt syntax only: no guessing at passwords or arbitrary program input.
        guard line.utf8.count < 4096,
              let regex = try? NSRegularExpression(pattern: #"^(?:\[[^\]\r\n]*[A-Za-z0-9_.-]+@[^\]\r\n]+\]|[A-Za-z0-9_.-]+@[^\s]+(?:\s+[^#$%❯>\r\n]*)?)\s*[#$%❯>] (.*)$"#),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let range = Range(match.range(at: 1), in: line) else { return nil }
        let value = String(line[range])
        guard !value.isEmpty, value.first?.isWhitespace == false, CommandSuggestion.safe(value) else { return nil }
        return value
    }
    private func draft() -> String? {
        guard let terminal, terminal.window?.firstResponder === terminal,
              let line = terminal.getTerminal().inputLineAtCursor() else { return nil }
        return Self.draft(line)
    }
    func dismiss() {
        guard armed || !rows.isEmpty || cycleBase != nil else { return }
        armed = false; generation = UUID(); rows = []; selected = 0
        cycleBase = nil; inserted = ""; waitingFor = nil; navigated = false
    }
    func inputWillChange(_ event: NSEvent) {
        let normal = event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        let text = event.characters ?? ""
        let valid = normal && !text.isEmpty && text.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value < 0xf700 }
        let before = draft()
        dismiss()
        guard enabled(), valid else { return }
        armed = true; previousDraft = before
    }
    func outputChanged() {
        if !rows.isEmpty, let terminal { cursorLine = terminal.completionCursorLine }
        guard enabled(), armed else { if !enabled() { dismiss() }; return }
        guard let current = draft() else { rows = []; return }
        if let waitingFor {
            if current == waitingFor { self.waitingFor = nil }
            return
        }
        guard cycleBase == nil, current != previousDraft else { return }
        previousDraft = current
        let token = UUID(); generation = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self, self.generation == token, self.draft() == current else { return }
            CompletionCatalog.shared.load(local: self.isLocal()) { [weak self] commands, hosts in
                guard let self, self.generation == token, self.enabled(), self.draft() == current else { return }
                let publish: ([CommandHistory.Entry]) -> Void = { [weak self] entries in
                    guard let self, self.generation == token, self.draft() == current else { return }
                    var found: [CommandSuggestion] = []
                    if !current.contains(" ") {
                        found += commands.filter { $0.hasPrefix(current) }.map { CommandSuggestion(value: $0 + " ", detail: CompletionCatalog.details[$0] ?? (self.isLocal() ? "Local command" : "Common command")) }
                    } else if self.isLocal(), current.hasPrefix("ssh "), current.split(separator: " ").count <= 2 {
                        let prefix = String(current.dropFirst(4))
                        if !prefix.hasPrefix("-"), !prefix.contains("@") {
                            found += hosts.filter { $0.hasPrefix(prefix) }.map { CommandSuggestion(value: "ssh " + $0 + " ", detail: "SSH config") }
                        }
                    }
                    found += entries.map { CommandSuggestion(value: $0.command, detail: "Command history") }
                    var seen = Set<String>()
                    self.rows = Array(found.filter { row in
                        let lower = row.value.lowercased()
                        return row.value.hasPrefix(current) && row.value != current && CommandSuggestion.safe(row.value) && !["password", "passwd", "token=", "secret=", "sshpass"].contains(where: lower.contains) && seen.insert(row.value).inserted
                    }.prefix(40))
                    self.selected = 0
                    if let terminal = self.terminal { self.cursorLine = terminal.completionCursorLine }
                }
                if let history = self.history { history.suggestions(current, target: self.target, completion: publish) } else { publish([]) }
            }
        }
    }
    func handle(_ event: NSEvent) -> Bool {
        guard enabled(), let terminal else { dismiss(); return false }
        if event.keyCode == 53, !rows.isEmpty { dismiss(); return true }
        if [UInt16(125), 126].contains(event.keyCode),
           event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           !rows.isEmpty, draft() != nil {
            selected = (selected + (event.keyCode == 125 ? 1 : rows.count - 1)) % rows.count
            navigated = true
            return true
        }
        guard event.keyCode == 48, event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
              !rows.isEmpty, let current = draft() else { return false }
        guard waitingFor == nil else { return true }
        if let base = cycleBase {
            guard current == base + inserted, inserted.utf8.allSatisfy({ $0 < 128 }) else { dismiss(); return false }
            if !navigated { selected = (selected + (event.modifierFlags.contains(.shift) ? rows.count - 1 : 1)) % rows.count }
            navigated = false
            let next = String(rows[selected].value.dropFirst(base.count))
            waitingFor = base + next
            terminal.send(source: terminal, data: (Array(repeating: UInt8(127), count: inserted.utf8.count) + Array(next.utf8))[...])
            inserted = next
        } else {
            guard rows[selected].value.hasPrefix(current) else { dismiss(); return false }
            navigated = false
            cycleBase = current
            inserted = String(rows[selected].value.dropFirst(current.count))
            waitingFor = current + inserted
            terminal.send(source: terminal, data: Array(inserted.utf8)[...])
        }
        return true
    }
}

enum CompletionLayout {
    static func frame(in size: CGSize, line: CGRect, count: Int) -> CGRect? {
        guard count > 0, size.width >= 180, line.minY >= 0, line.maxY <= size.height else { return nil }
        let gap: CGFloat = 8
        let above = max(0, line.minY - gap)
        let below = max(0, size.height - line.maxY - gap)
        let desired = CGFloat(min(count, 6)) * 30 + 44
        let useBelow = below >= desired || (above < desired && below >= above)
        let available = useBelow ? below : above
        guard available >= 74 else { return nil }
        let height = min(desired, available)
        return CGRect(x: 8, y: useBelow ? line.maxY + gap : line.minY - gap - height,
                      width: min(620, size.width - 16), height: height)
    }
}

struct CompletionPopup: View {
    @ObservedObject var model: TerminalCompletion
    var body: some View {
        GeometryReader { geometry in
          if !model.rows.isEmpty,
             let rect = CompletionLayout.frame(in: geometry.size, line: model.terminal?.completionCursorLine ?? model.cursorLine, count: model.rows.count) {
            VStack(alignment: .leading, spacing: 4) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                                HStack {
                                    Text(row.value).font(.system(.body, design: .monospaced)).lineLimit(1)
                                    Spacer()
                                    Text(tr(row.detail)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }.padding(5).background(index == model.selected ? Color.accentColor.opacity(0.25) : .clear).id(index)
                            }
                        }
                    }.frame(height: rect.height - 44)
                    .onChange(of: model.selected) { value in proxy.scrollTo(value) }
                }
                Text("Up/Down: select    Tab: complete    Esc: shell").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }.padding(10).frame(width: rect.width, height: rect.height)
                .background(.regularMaterial).cornerRadius(8)
                .position(x: rect.midX, y: rect.midY)
          }
        }.allowsHitTesting(false)
    }
}
