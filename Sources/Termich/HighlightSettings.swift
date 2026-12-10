import SwiftUI
import AppKit

private func highlightHex(_ color: SwiftUI.Color) -> UInt32 {
    guard let c = NSColor(color).usingColorSpace(.sRGB) else { return 0 }
    func channel(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
    return channel(c.redComponent) << 16 | channel(c.greenComponent) << 8 | channel(c.blueComponent)
}
struct HighlightProfileEditor: View {
    @Binding var theme: TerminalTheme
    private var settings: HighlightSettings { theme.highlighting ?? HighlightSettings() }
    private func change(_ update: (inout HighlightSettings) -> Void) {
        var value = settings; update(&value); theme.highlighting = value
    }
    private func editRule(_ id: UUID, _ update: (inout CustomHighlightRule) -> Void) {
        change { settings in
            if let index = settings.customRules.firstIndex(where: { $0.id == id }) { update(&settings.customRules[index]) }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text("Automatické zvýrazňování").font(.headline)
            Toggle("Zvýrazňovat výstup v tomto profilu", isOn: Binding(get: { settings.enabled }, set: { enabled in change { $0.enabled = enabled } }))
                .help("Rozlišovat stavy, adresy a podrobné výpisy přímo v Termichu bez nastavení serveru.")
            Text("Barvy programů mají přednost. V celoobrazovkové alternativní obrazovce je zvýrazňování vypnuté.")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Automaticky rozpoznávat logy a agenty", isOn: Binding(get: { settings.logFormattingEnabled != false }, set: { enabled in change { $0.logFormattingEnabled = enabled } }))
                .disabled(!settings.enabled)
            Text("Access logy, pole User-Agent v JSON a textových záznamech. Sousední IP mají odlišné barvy; role adres se neodhadují. Boti se určují podle uvedeného agenta, jejich identita se neověřuje.")
                .font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(HighlightGroup.allCases) { group in
                    HStack {
                        Toggle(tr(group.label), isOn: Binding(get: { !settings.disabledGroups.contains(group) }, set: { enabled in
                            change { if enabled { $0.disabledGroups.remove(group) } else { $0.disabledGroups.insert(group) } }
                        }))
                        Spacer(minLength: 4)
                        ColorPicker(tr(group.label), selection: Binding(get: { themeColor(OutputHighlighter.color(group, in: theme)) }, set: { color in change { $0.colors[group.rawValue] = highlightHex(color) } }), supportsOpacity: false)
                            .labelsHidden().help(tr(group.label))
                    }.font(.caption)
                }
            }.disabled(!settings.enabled)
            HStack {
                Text("Vlastní slova a fráze").font(.headline)
                Spacer()
                Button("Přidat pravidlo") { change { $0.customRules.append(CustomHighlightRule(color: theme.ansi[5])) } }
                    .disabled(settings.customRules.count >= 32)
            }
            Text("Až 32 pravidel, každá fráze nejvýše 128 znaků UTF-16. Bez rozlišení velikosti písmen.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(settings.customRules) { rule in
                HStack {
                    Toggle("Aktivní", isOn: Binding(get: { rule.enabled }, set: { enabled in editRule(rule.id) { $0.enabled = enabled } })).labelsHidden().help("Zapnout vlastní pravidlo.")
                    TextField("Slovo nebo fráze", text: Binding(get: { rule.text }, set: { text in editRule(rule.id) { $0.text = text } })).textFieldStyle(.roundedBorder)
                    ColorPicker("Barva pravidla", selection: Binding(get: { themeColor(rule.color) }, set: { color in editRule(rule.id) { $0.color = highlightHex(color) } }), supportsOpacity: false).labelsHidden()
                    Button { change { $0.customRules.removeAll { $0.id == rule.id } } } label: { Image(systemName: "trash") }.help("Odebrat pravidlo.")
                }
                if rule.text.utf16.count > 128 { Text("Fráze je příliš dlouhá; zkraťte ji na nejvýše 128 znaků UTF-16.").font(.caption).foregroundStyle(.red) }
            }
            Button("Obnovit barvy zvýrazňování z palety") { change { $0.colors = [:] } }
            Text("Náhled zvýrazňování").font(.headline)
            HighlightPreview(theme: theme).frame(height: max(180, (theme.fontSize ?? 14) * 9)).clipShape(RoundedRectangle(cornerRadius: 6))
            Text("Náhled logů").font(.headline)
            HighlightPreview(theme: theme, logSample: true).frame(height: max(210, (theme.fontSize ?? 14) * 12)).clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

// A real terminal view uses the same matcher, SGR handling, font and renderer
// as live sessions. The sample contains no ANSI color sequences.
final class HighlightPreviewMount: NSView {
    let terminal = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 660, height: 190))
    private var sample = ""
    override init(frame: NSRect) {
        super.init(frame: frame)
        terminal.inputSink = { _ in }
        addSubview(terminal)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(theme: TerminalTheme, compact: Bool, logSample: Bool = false) {
        terminal.textBrightness = CGFloat(theme.resolvedTextBrightness)
        terminal.font = TerminalFonts.resolve(theme.fontName ?? "", compact ? 12 : (theme.fontSize ?? 14))
        terminal.nativeBackgroundColor = themeNSColor(theme.background)
        terminal.layer?.backgroundColor = themeNSColor(theme.background).cgColor
        terminal.nativeForegroundColor = themeNSColor(theme.foreground)
        terminal.installColors(theme.palette)
        terminal.configureHighlighting(theme)
        sample = logSample ? LogHighlighting.preview : compact ? "[INFO] 192.168.1.10 · [ERROR] failed\ndrwxr-xr-x 3 me staff 512 Dec 6 12:35 Documents\n-rwxr-xr-x 1 me staff 128 Dec 6 12:35 start.sh" : OutputHighlighter.preview
        renderSample()
    }
    private func renderSample() {
        guard bounds.width > 30, bounds.height > 15 else { return }
        terminal.frame = bounds
        terminal.feed(text: "\u{1b}[?25l\u{1b}[0m\u{1b}[2J\u{1b}[H" + sample.replacingOccurrences(of: "\n", with: "\r\n"))
        terminal.needsDisplay = true
    }
    override func layout() { super.layout(); if terminal.frame != bounds { renderSample() } }
    override func resizeSubviews(withOldSize oldSize: NSSize) { super.resizeSubviews(withOldSize: oldSize); renderSample() }
}
struct HighlightPreview: NSViewRepresentable {
    let theme: TerminalTheme
    var compact = false
    var logSample = false
    func makeNSView(context: Context) -> HighlightPreviewMount {
        HighlightPreviewMount(frame: NSRect(x: 0, y: 0, width: 660, height: 190))
    }
    func updateNSView(_ view: HighlightPreviewMount, context: Context) { view.configure(theme: theme, compact: compact, logSample: logSample) }
}
