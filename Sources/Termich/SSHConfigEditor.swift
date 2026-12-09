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
                Button("Uložit") {
                    guard let file else { return }
                    do { try SSHConfiguration.save(text, file: file); reload() } catch { self.error = error.localizedDescription }
                }.disabled(!dirty).keyboardShortcut("s", modifiers: .command)
                Button("Hotovo") { dismiss() }.disabled(dirty)
            }
            Text("Vyberte hlavní konfiguraci nebo soubor Include. Změny platí pro nová připojení.").foregroundStyle(.secondary)
            HStack(spacing: 0) {
                List(files) { item in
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
                    SSHTextEditor(text: $text)
                        .accessibilityLabel("Obsah SSH konfigurace")
                }.padding(10)
            }
            if dirty { Text("Před přepnutím souboru změny uložte nebo vraťte.").font(.caption) }
            if !warnings.isEmpty { ScrollView { Text(warnings.joined(separator: "\n")).font(.caption).foregroundStyle(.orange).textSelection(.enabled) }.frame(maxHeight: 65) }
        }.padding(20).frame(width: 940, height: 640)
            .onAppear { reload() }.interactiveDismissDisabled(dirty)
            .alert("SSH konfiguraci nelze uložit", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
    }
}

/// Plain text with typographic substitutions disabled: SSH syntax must remain literal.
struct SSHTextEditor: NSViewRepresentable {
    @Binding var text: String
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
        guard let editor = scroll.documentView as? NSTextView, editor.string != text else { return }
        editor.string = text
        editor.undoManager?.removeAllActions()
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SSHTextEditor
        init(_ parent: SSHTextEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            if let editor = notification.object as? NSTextView { parent.text = editor.string }
        }
    }
}
