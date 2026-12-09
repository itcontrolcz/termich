import SwiftUI
import AppKit

struct SSHConfigEditor: View {
    @Environment(\.dismiss) private var dismiss
    var root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh/config")
    @State private var files: [SSHConfiguration.File] = []
    @State private var selected = ""
    @State private var text = ""
    @State private var warnings: [String] = []
    @State private var error: String?
    @State private var confirmClose = false
    @State private var query = ""
    @State private var findRequest = 0
    @State private var findForward = true
    @FocusState private var searchFocused: Bool
    private var filteredFiles: [SSHConfiguration.File] {
        files.filter { query.isEmpty || $0.url.path.localizedCaseInsensitiveContains(query) || $0.text.localizedCaseInsensitiveContains(query) || ($0.id == selected && (dirty || text.localizedCaseInsensitiveContains(query))) }
    }
    private func close() { if dirty { confirmClose = true } else { dismiss() } }
    private func save(closeAfter: Bool = false) {
        guard let file else { return }
        do { try SSHConfiguration.save(text, file: file); if closeAfter { dismiss() } else { reload() } }
        catch { self.error = error.localizedDescription }
    }
    private func find(_ forward: Bool) { findForward = forward; findRequest += 1 }
    private var file: SSHConfiguration.File? { files.first { $0.id == selected } }
    private var dirty: Bool { file.map { $0.text != text } ?? false }
    private func reload() {
        warnings = []
        files = SSHConfiguration.files(root: root, warnings: &warnings)
        if !files.contains(where: { $0.id == selected }) { selected = files.first?.id ?? "" }
        text = file?.text ?? ""
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SSH konfigurace").font(.title2.bold())
                Spacer()
                Button("Otevřít soubor…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = false
                    guard panel.runModal() == .OK, let url = panel.url else { return }
                    do {
                        let url = url.resolvingSymlinksInPath()
                        let item = SSHConfiguration.File(url: url, text: try String(contentsOf: url, encoding: .utf8))
                        if !files.contains(where: { $0.id == item.id }) { files.append(item) }
                        selected = item.id; text = item.text
                    } catch { self.error = error.localizedDescription }
                }.disabled(dirty)
                Button("Načíst znovu") { reload() }.disabled(dirty)
                Button("Vrátit změny") { text = file?.text ?? "" }.disabled(!dirty)
                Button("Uložit") { save() }.disabled(!dirty).keyboardShortcut("s", modifiers: .command)
                Button { close() } label: { Image(systemName: "xmark").frame(width: 24, height: 24) }
                    .buttonStyle(.plain).help("Zavřít editor SSH").accessibilityLabel("Zavřít editor SSH")
                    .keyboardShortcut(.cancelAction)
            }
            Text("Vyberte hlavní konfiguraci nebo soubor Include. Změny platí pro nová připojení.").foregroundStyle(.secondary)
            HStack {
                Button { searchFocused = true } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.plain).help("Hledat v SSH konfiguracích…").keyboardShortcut("f", modifiers: .command)
                TextField("Hledat v SSH konfiguracích…", text: $query).textFieldStyle(.roundedBorder)
                    .focused($searchFocused).onSubmit { find(true) }
                Text(String(format: tr("%d souborů · %d shod v souboru"), filteredFiles.count, SSHSearch.ranges(in: text, query: query).count))
                    .font(.caption).foregroundStyle(.secondary)
                Button { find(false) } label: { Image(systemName: "chevron.up") }
                    .help("Předchozí shoda").disabled(query.isEmpty).keyboardShortcut("g", modifiers: [.command, .shift])
                Button { find(true) } label: { Image(systemName: "chevron.down") }
                    .help("Další shoda").disabled(query.isEmpty).keyboardShortcut("g", modifiers: .command)
                if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.help("Vymazat hledání") }
            }
            HStack(spacing: 0) {
                List(filteredFiles) { item in
                    Button { selected = item.id; text = item.text } label: {
                        VStack(alignment: .leading) {
                            Text(item.url.lastPathComponent).fontWeight(item.id == selected ? .bold : .regular)
                            Text(item.url.path).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(5)
                            .background(item.id == selected ? Color.accentColor.opacity(0.15) : .clear)
                    }.buttonStyle(.plain).disabled(dirty && item.id != selected)
                }.frame(width: 240)
                VStack(alignment: .leading) {
                    Text(selected + (dirty ? " *" : "")).font(.caption).textSelection(.enabled)
                    SSHTextEditor(text: $text, query: query, findRequest: findRequest, findForward: findForward).id(selected)
                        .accessibilityLabel("Obsah SSH konfigurace")
                }.padding(10)
            }
            if dirty { Text("Před přepnutím souboru změny uložte nebo vraťte.").font(.caption) }
            if !warnings.isEmpty { ScrollView { Text(warnings.joined(separator: "\n")).font(.caption).foregroundStyle(.orange).textSelection(.enabled) }.frame(maxHeight: 65) }
        }.padding(20).frame(width: 940, height: 640)
            .onAppear { reload() }.interactiveDismissDisabled(dirty)
            .confirmationDialog("Uložit změny před zavřením?", isPresented: $confirmClose, titleVisibility: .visible) {
                Button("Uložit a zavřít") { save(closeAfter: true) }
                Button("Zahodit změny a zavřít", role: .destructive) { dismiss() }
                Button("Zrušit", role: .cancel) {}
            }
            .alert("SSH konfiguraci nelze uložit", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
    }
}

/// Plain text with typographic substitutions disabled: SSH syntax must remain literal.
struct SSHTextEditor: NSViewRepresentable {
    @Binding var text: String
    var query = ""
    var findRequest = 0
    var findForward = true
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        let editor = NSTextView()
        editor.isRichText = false
        editor.allowsUndo = true
        editor.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.usesFindBar = true
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.textContainerInset = NSSize(width: 8, height: 8)
        editor.string = text
        editor.delegate = context.coordinator
        scroll.documentView = editor
        scroll.hasVerticalScroller = true
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? NSTextView else { return }
        if editor.string != text { editor.string = text; editor.undoManager?.removeAllActions() }
        context.coordinator.highlight(editor)
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SSHTextEditor
        private var lastQuery = "", lastText = ""
        private var lastRequest = 0
        private var ranges: [NSRange] = []
        private var current = -1
        func highlight(_ editor: NSTextView) {
            if lastQuery != parent.query || lastText != editor.string {
                let queryChanged = lastQuery != parent.query
                lastQuery = parent.query; lastText = editor.string
                ranges = SSHSearch.ranges(in: editor.string, query: parent.query); current = -1
                let full = NSRange(location: 0, length: (editor.string as NSString).length)
                editor.layoutManager?.removeTemporaryAttribute(.backgroundColor, forCharacterRange: full)
                if queryChanged, let first = ranges.first { editor.scrollRangeToVisible(first) }
                for range in ranges { editor.layoutManager?.addTemporaryAttribute(.backgroundColor, value: NSColor.systemYellow.withAlphaComponent(0.35), forCharacterRange: range) }
            }
            guard lastRequest != parent.findRequest else { return }
            lastRequest = parent.findRequest
            guard !ranges.isEmpty else { return }
            current = parent.findForward ? (current + 1) % ranges.count : (current <= 0 ? ranges.count - 1 : current - 1)
            editor.setSelectedRange(ranges[current]); editor.scrollRangeToVisible(ranges[current])
        }
        init(_ parent: SSHTextEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            if let editor = notification.object as? NSTextView { parent.text = editor.string }
        }
    }
}

enum SSHSearch {
    static func ranges(in text: String, query: String) -> [NSRange] {
        guard !query.isEmpty else { return [] }
        let source = text as NSString
        var result: [NSRange] = [], start = 0
        while start < source.length {
            let range = source.range(of: query, options: .caseInsensitive, range: NSRange(location: start, length: source.length - start))
            guard range.location != NSNotFound, range.length > 0 else { break }
            result.append(range); start = NSMaxRange(range)
        }
        return result
    }
}
