import AppKit
import SwiftUI
@_spi(TermichInput) import SwiftTerm

final class TerminalHistorySearch: ObservableObject {
    weak var terminal: TerminalSurface?
    weak var history: CommandHistory?
    var target = ""
    var enabled: () -> Bool = { false }
    @Published private(set) var shown = false
    @Published var allConnections = false { didSet { if shown { refresh(debounce: false) } } }
    @Published var query = "" { didSet { if shown { refresh() } } }
    @Published private(set) var rows: [CommandHistory.Entry] = []
    @Published private(set) var selected = 0
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private(set) var hasOlder = false
    private var nextBefore: Int64?
    private var originalLine: String?
    private var originalDraft = ""
    private var generation = UUID()
    private var work: DispatchWorkItem?
    init(terminal: TerminalSurface) { self.terminal = terminal }
    @discardableResult func begin() -> Bool {
        guard enabled(), let terminal, terminal.window != nil,
              let line = terminal.getTerminal().inputLineAtCursor(),
              let draft = TerminalCompletion.draft(line, allowEmpty: true) else { return false }
        terminal.completion.dismiss()
        allConnections = false
        originalLine = line; originalDraft = draft
        query = draft; shown = true
        refresh(debounce: false)
        return true
    }
    func dismiss() {
        work?.cancel(); work = nil; generation = UUID()
        shown = false; rows = []; loading = false; originalLine = nil
        terminal?.onFocus?()
        terminal?.window?.makeFirstResponder(terminal)
    }
    func refresh(debounce: Bool = true, older: Bool = false) {
        guard shown, let history else { return }
        work?.cancel()
        let token = UUID(); generation = token
        let before = older ? nextBefore : nil
        if !older { rows = []; selected = 0 }
        loading = true; error = nil; hasOlder = false
        let query = self.query
        let item = DispatchWorkItem { [weak self, weak history] in
            guard let self, let history, self.shown, self.generation == token else { return }
            history.loadPage(query, target: self.allConnections ? nil : self.target, before: before, commandsOnly: true) { [weak self] result in
                guard let self, self.shown, self.generation == token else { return }
                self.loading = false
                switch result {
                case .success(let entries):
                    self.nextBefore = entries.prefix(200).last?.id
                    let safe = entries.prefix(200).filter { CommandSuggestion.safe($0.command) }
                    self.rows = older ? self.rows + safe : Array(safe)
                    self.hasOlder = entries.count > 200
                case .failure(let error): self.error = error.localizedDescription
                }
            }
        }
        work = item
        DispatchQueue.main.asyncAfter(deadline: .now() + (debounce ? 0.12 : 0), execute: item)
    }
    static func originLabel(_ target: String) -> String {
        if target.hasPrefix("ssh:") { return String(target.dropFirst(4)) }
        if target.hasPrefix("shell:") { return tr("Místní shell") + " · " + URL(fileURLWithPath: String(target.dropFirst(6))).lastPathComponent }
        return target
    }
    func move(_ offset: Int) {
        guard !rows.isEmpty else { return }
        selected = min(max(selected + offset, 0), rows.count - 1)
    }
    @discardableResult func accept(_ index: Int? = nil) -> Bool {
        let index = index ?? selected
        guard shown, rows.indices.contains(index), enabled(), let terminal,
              terminal.getTerminal().inputLineAtCursor() == originalLine else {
            error = tr("The terminal input changed. Close search and try again.")
            return false
        }
        let command = rows[index].command
        guard CommandSuggestion.safe(command) else { return false }
        // The recognized prompt has its caret at the end of one input line.
        // Ctrl-U clears that draft in the shell; no newline is ever sent.
        let data = (originalDraft.isEmpty ? [] : [UInt8(21)]) + Array(command.utf8)
        dismiss()
        terminal.send(source: terminal, data: data[...])
        return true
    }
}

struct TerminalHistorySearchPopup: View {
    @ObservedObject var model: TerminalHistorySearch
    @Environment(\.applicationTheme) private var theme
    var body: some View {
        GeometryReader { geometry in
            if model.shown {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(tr(model.allConnections ? "Search command history · all connections" : "Search command history · current connection")).font(.headline)
                        Spacer()
                        Button { model.dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(.plain).help(tr("Close"))
                    }
                    ConnectionPickerSearch(text: $model.query, onMove: model.move, onSubmit: { model.accept() }, onCancel: { model.dismiss() }, placeholder: "Search commands…")
                        .frame(height: 24)
                    Picker(tr("History scope"), selection: $model.allConnections) {
                        Text(tr("This connection")).tag(false)
                        Text(tr("All Termich")).tag(true)
                    }.pickerStyle(.segmented).frame(maxWidth: 320)
                    if let error = model.error { Text(error).font(.caption).foregroundStyle(.red) }
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, entry in
                                    Button { model.accept(index) } label: {
                                        HStack {
                                            Text(entry.command).font(.system(.body, design: .monospaced)).lineLimit(2)
                                            Spacer(minLength: 6)
                                            if model.allConnections { Text(TerminalHistorySearch.originLabel(entry.target)).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                                        }
                                            .frame(maxWidth: .infinity, alignment: .leading).padding(6)
                                            .background(index == model.selected ? theme.accentColor.opacity(0.25) : .clear).contentShape(Rectangle())
                                    }.buttonStyle(.plain).focusable(false).id(index)
                                }
                                if model.hasOlder { Button(tr("Load older commands")) { model.refresh(debounce: false, older: true) } }
                                if !model.loading && model.rows.isEmpty && model.error == nil { Text(tr("No matching commands")).foregroundStyle(.secondary) }
                            }
                        }.onChange(of: model.selected) { proxy.scrollTo($0) }
                    }
                    if model.loading { ProgressView().controlSize(.small) }
                    Text(tr("↑ ↓: select    Enter or click: insert    Esc: close")).font(.caption).foregroundStyle(.secondary)
                }.padding(14).frame(width: min(660, max(180, geometry.size.width - 24)), height: min(340, max(140, geometry.size.height - 30)))
                    .foregroundStyle(theme.foregroundColor).background(theme.sidebarColor).cornerRadius(8).shadow(radius: 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 8)
            }
        }.allowsHitTesting(model.shown)
    }
}
