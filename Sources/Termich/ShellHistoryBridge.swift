import AppKit
@_spi(TermichInput) import SwiftTerm

/// Opt-in csh integration. Only a configured editor key is sent to the
/// existing PTY; no login, password, shell command line or history file is used.
final class ShellHistoryBridge {
    static let setup = #"""
if ($?prompt) then
    bindkey -c '^X^R' '/usr/bin/printf "\\033]777;termich-history;data;"; history -h 2000 | /usr/bin/tail -c 262144 | /usr/bin/od -An -v -tx1; /usr/bin/printf "\\007"'
    /usr/bin/printf '\033]777;termich-history;ready\007'
endif
"""#
    weak var terminal: TerminalSurface?
    var onReady: (() -> Void)?
    var onHistory: (([String]) -> Void)?
    var onFailure: (() -> Void)?
    private(set) var source: String?
    private(set) var pending = false
    private var generation = UUID()
    init(terminal: TerminalSurface) {
        self.terminal = terminal
        let previous = terminal.getTerminal().parser.oscHandlers[777]
        terminal.getTerminal().parser.oscHandlers[777] = { [weak self] data in
            let prefix = Array("termich-history;".utf8)
            guard data.starts(with: prefix) else { previous?(data); return }
            guard let self else { return }
            let body = data.dropFirst(prefix.count)
            if body.elementsEqual(Array("ready".utf8)) {
                DispatchQueue.main.async { [weak self] in self?.onReady?() }
            } else if body.starts(with: Array("data;".utf8)), self.pending {
                self.pending = false
                let token = self.generation
                let commands = Self.decode(body.dropFirst(5))
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == token else { return }
                    if let commands { self.onHistory?(commands) } else { self.onFailure?() }
                }
            }
        }
    }
    func markReady(source: String) {
        if self.source != source { invalidate() }
        self.source = source
    }
    func invalidate() { source = nil; pending = false; generation = UUID() }
    @discardableResult func request(source: String) -> Bool {
        guard self.source == source, !pending, let terminal else { return false }
        pending = true; let token = UUID(); generation = token
        terminal.send(source: terminal, data: [UInt8(24), UInt8(18)][...])
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.pending, self.generation == token else { return }
            self.pending = false; self.onFailure?()
        }
        return true
    }
    static func decode(_ encoded: ArraySlice<UInt8>) -> [String]? {
        guard encoded.count <= 1_200_000 else { return nil }
        var bytes: [UInt8] = [], high: UInt8?
        for byte in encoded {
            if [9,10,13,32].contains(byte) { continue }
            let value: UInt8
            switch byte {
            case 48...57: value = byte - 48
            case 65...70: value = byte - 55
            case 97...102: value = byte - 87
            default: return nil
            }
            if let first = high { bytes.append(first * 16 + value); high = nil }
            else { high = value }
            guard bytes.count <= 262144 else { return nil }
        }
        guard high == nil, var text = String(bytes: bytes, encoding: .utf8) else { return nil }
        if bytes.count == 262144, let end = text.firstIndex(of: "\n") { text = String(text[text.index(after: end)...]) }
        var seen = Set<String>()
        return Array(text.components(separatedBy: .newlines).reversed().filter {
            CommandSuggestion.safe($0) && $0.first?.isWhitespace == false && CommandHistory.isUserCommand($0) && seen.insert(CommandSuggestion.identity($0)).inserted
        }.prefix(2000))
    }
}
