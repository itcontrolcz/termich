import SwiftUI
import AppKit

struct TerminalFonts {
    static let available = NSFontManager.shared.availableFonts.filter { NSFont(name: $0, size: 14)?.isFixedPitch == true }.sorted()
    static func resolve(_ name: String, _ size: Double) -> NSFont {
        let size = size.isFinite ? min(max(size, 8), 40) : 14
        return NSFont(name: name, size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
    }
}

struct ProfileFontPreview: View {
    let theme: TerminalTheme
    let fallbackFontName: String
    let fallbackFontSize: Double
    var body: some View {
        ScrollView(.horizontal) {
            Text("AaBb 0123456789 · Příliš žluťoučký kůň\nme@mac ~ ❯ ls -la")
                .font(.custom(TerminalFonts.resolve(theme.fontName ?? fallbackFontName, theme.fontSize ?? fallbackFontSize).fontName, size: theme.fontSize ?? fallbackFontSize))
                .foregroundStyle(themeColor(theme.foreground).opacity(theme.resolvedTextBrightness))
                .padding(12)
        }.frame(height: max(75, (theme.fontSize ?? fallbackFontSize) * 2.8))
            .background(themeColor(theme.background)).cornerRadius(8)
    }
}

extension Store {
    func applyFonts() {
        sessions.forEach { $0.terminal.font = TerminalFonts.resolve(theme.fontName ?? fontName, theme.fontSize ?? fontSize) }
    }
    func makeProfileDraft() -> TerminalTheme {
        var draft = theme
        if !importedThemes.contains(where: { $0.id == draft.id }) { draft.name += tr(" vlastní") }
        draft.fontName = draft.fontName ?? fontName
        draft.fontSize = draft.fontSize ?? fontSize
        return draft
    }
    func saveProfile(_ draft: TerminalTheme) throws {
        let isCustom = importedThemes.contains(where: { $0.id == draft.id })
        let profile = TerminalTheme(id: isCustom ? draft.id : "imported-" + UUID().uuidString,
            name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("Vlastní profil") : draft.name,
            background: draft.background, foreground: draft.foreground, accent: draft.accent, sidebar: draft.sidebar,
            selection: draft.selection, ansi: draft.ansi, highlighting: draft.highlighting, light: draft.light, cursor: draft.cursor,
            fontName: draft.fontName ?? fontName, fontSize: draft.fontSize ?? fontSize, textBrightness: draft.textBrightness)
        var updated = importedThemes.filter { $0.id != profile.id }
        updated.append(profile)
        let data = try JSONEncoder().encode(updated)
        preferences.set(data, forKey: "importedThemes")
        importedThemes = updated
        themeID = profile.id
    }
}

struct ProfileEditor: View {
    @ObservedObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ViewState private var draft: TerminalTheme
    @ViewState private var error: String?
    init(store: Store) {
        self.store = store
        _draft = State(initialValue: store.makeProfileDraft())
    }
    private func binding(_ key: WritableKeyPath<TerminalTheme, UInt32>) -> Binding<SwiftUI.Color> {
        Binding(get: { themeColor(draft[keyPath: key]) }, set: { draft[keyPath: key] = hex($0) })
    }
    private func hex(_ color: SwiftUI.Color) -> UInt32 {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return 0 }
        func ch(_ x: CGFloat) -> UInt32 { UInt32((min(max(x, 0), 1) * 255).rounded()) }
        return ch(c.redComponent) << 16 | ch(c.greenComponent) << 8 | ch(c.blueComponent)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Editor profilu").font(.title2.bold()); Spacer()
                Button("Zrušit") { dismiss() }.keyboardShortcut(.cancelAction).help("Zahodit neuložené změny profilu.")
                Button("Uložit profil") {
                    do {
                        try store.saveProfile(draft); dismiss()
                    } catch { self.error = error.localizedDescription }
                }.keyboardShortcut(.defaultAction).help("Uložit písmo a barvy do profilu a použít je.")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TextField("Název profilu", text: $draft.name).textFieldStyle(.roundedBorder).help("Pojmenovat vlastní profil.")
                    Text("Písmo profilu").font(.headline)
                    Picker("Písmo", selection: Binding(get: { draft.fontName ?? store.fontName }, set: { draft.fontName = $0 })) {
                        Text("Systémové monospace").tag("")
                        ForEach(TerminalFonts.available, id: \.self) { Text($0).tag($0) }
                    }.help("Vybrat monospace písmo uložené v tomto profilu.")
                    Stepper(String(format: tr("Velikost: %d bodů"), Int(draft.fontSize ?? store.fontSize)), value: Binding(get: { draft.fontSize ?? store.fontSize }, set: { draft.fontSize = $0 }), in: 8...40, step: 1).help("Změnit velikost písma tohoto profilu (8–40 bodů).")
                    ProfileFontPreview(theme: draft, fallbackFontName: store.fontName, fallbackFontSize: store.fontSize)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Terminal text brightness").font(.headline)
                            Spacer()
                            Text("\(Int((draft.resolvedTextBrightness * 100).rounded())) %").monospacedDigit()
                        }
                        Slider(value: Binding(get: { draft.resolvedTextBrightness }, set: { draft.textBrightness = $0 }), in: 0.4...1, step: 0.05)
                            .help("Reduce the brightness of terminal text and colors without changing application appearance.")
                        Text("The preview updates immediately. Save the profile to apply it to open terminals.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Reset brightness") { draft.textBrightness = nil }.font(.caption)
                    }
                    Text("Barvy profilu").font(.headline)
                    HStack {
                        ColorPicker("Pozadí", selection: binding(\.background), supportsOpacity: false).help("Změnit barvu pozadí terminálu.")
                        ColorPicker("Text", selection: binding(\.foreground), supportsOpacity: false).help("Změnit základní barvu textu.")
                        ColorPicker("Akcent", selection: binding(\.accent), supportsOpacity: false).help("Změnit barvu zvýraznění ovládání.")
                    }
                    HStack {
                        ColorPicker("Levý panel", selection: binding(\.sidebar), supportsOpacity: false).help("Změnit pozadí seznamu spojení.")
                        ColorPicker("Výběr", selection: binding(\.selection), supportsOpacity: false).help("Změnit barvu označeného textu.")
                        ColorPicker("Kurzor", selection: Binding(get: { themeColor(draft.cursor ?? draft.accent) }, set: { draft.cursor = hex($0) }), supportsOpacity: false).help("Změnit barvu textového kurzoru.")
                    }
                    Toggle("Světlé ovládací prvky", isOn: $draft.light).help("Zvolit světlý nebo tmavý vzhled ovládacích prvků.")
                    Text("ANSI barvy").font(.headline)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8)) {
                        ForEach(0..<16, id: \.self) { i in
                            ColorPicker("\(i)", selection: Binding(get: { themeColor(draft.ansi[i]) }, set: { draft.ansi[i] = hex($0) }), supportsOpacity: false).help(String(format: tr("ANSI barva %d pro barevný výstup programů."), i))
                        }
                    }
                    HighlightProfileEditor(theme: $draft)
                    ThemePreview(theme: draft)
                    if let error { Text(error).foregroundStyle(.red) }
                }.padding(4)
            }
        }.padding(24).frame(width: 710, height: 620)
    }
}
