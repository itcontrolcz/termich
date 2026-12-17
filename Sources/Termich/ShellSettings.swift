import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ShellChoice: Identifiable {
    let name: String
    let path: String
    var id: String { path }
    var available: Bool { FileManager.default.isExecutableFile(atPath: path) }
}

enum ShellCatalog {
    static var choices: [ShellChoice] {
        let groups: [(String, [String])] = [
            ("csh", ["/bin/csh"]), ("sh", ["/bin/sh"]),
            ("bash", ["/bin/bash", "/opt/homebrew/bin/bash", "/usr/local/bin/bash"]),
            ("zsh", ["/bin/zsh", "/opt/homebrew/bin/zsh", "/usr/local/bin/zsh"]),
            ("fish", ["/opt/homebrew/bin/fish", "/usr/local/bin/fish", "/usr/bin/fish"]),
            ("tcsh", ["/bin/tcsh"])
        ]
        return groups.flatMap { name, paths -> [ShellChoice] in
            let installed = paths.filter { FileManager.default.isExecutableFile(atPath: $0) }
            return (installed.isEmpty ? [paths[0]] : installed).map { ShellChoice(name: name, path: $0) }
        }
    }
    static var systemDefault: String {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        return FileManager.default.isExecutableFile(atPath: shell) ? shell : "/bin/sh"
    }
}

struct ShellSettings: View {
    @ObservedObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ViewState private var importError: String?
    @ViewState private var showEditor = false
    @ViewState private var showSSH = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Nastavení").font(.title2.bold())
                Spacer()
                Button("Hotovo") { dismiss() }.keyboardShortcut(.defaultAction).help("Zavřít nastavení.")
            }
            TabView {
                GeneralSettings(store: store).tabItem { Label("Obecné", systemImage: "globe") }
                KeyboardSettings(store: store).tabItem { Label("Klávesnice", systemImage: "keyboard") }
                VStack(alignment: .leading, spacing: 16) {
                    Text("SSH konfigurace").font(.headline)
                    Text("Upravte ~/.ssh/config i soubory načítané přes Include.")
                    Button("Otevřít editor SSH…") { showSSH = true }
                    Spacer()
                }.padding(20).tabItem { Label("SSH", systemImage: "network") }
                shellSettings.tabItem { Label("Shell", systemImage: "terminal") }
                PromptSettings(store: store).tabItem { Label("Prompt", systemImage: "text.cursor") }
                appearanceSettings.tabItem { Label("Profily", systemImage: "paintpalette") }
            }
        }.padding(24).frame(width: 750, height: 610)
            .foregroundStyle(store.applicationTheme.foregroundColor)
            .background(store.applicationTheme.backgroundColor)
            .tint(store.applicationTheme.accentColor)
            .preferredColorScheme(store.applicationTheme.light ? .light : .dark)
            .sheet(isPresented: $showSSH) { SSHConfigEditor() }
            .sheet(isPresented: $showEditor) { ProfileEditor(store: store) }
            .alert("Téma nelze importovat", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
                Button("OK") { importError = nil }
            } message: { Text(importError ?? "") }
    }
    private var shellSettings: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Výchozí shell").font(.headline)
            Picker("Shell pro nové místní terminály", selection: $store.preferredShell) {
                Text(tr("Systémový") + " — " + ShellCatalog.systemDefault).tag("")
                ForEach(ShellCatalog.choices) { shell in
                    Text(shell.available ? "\(shell.name) — \(shell.path)" : shell.name + " — " + tr("není nainstalovaný"))
                        .tag(shell.path).disabled(!shell.available)
                }
            }.labelsHidden().frame(maxWidth: .infinity).help("Vybrat shell pro nové místní terminály.")
            Text("Použije se při spuštění aplikace, pro nový místní terminál (⌘N) a pro nový panel při rozdělení okna. Otevřená přihlášení pokračují se svým shellem.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !store.preferredShell.isEmpty && !FileManager.default.isExecutableFile(atPath: store.preferredShell) {
                Text(String(format: tr("Uložený shell není dostupný. Použije se %@."), store.defaultShell))
                    .font(.callout).foregroundStyle(.orange)
            }
            Text(tr("Právě nastaveno:") + " " + store.defaultShell).font(.system(.caption, design: .monospaced))
            Text("Nenainstalované shelly jsou v nabídce vypnuté. Vzdálený shell při SSH přihlášení určuje server.")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
        }.padding(20)
    }
    private func chooseTheme() {
        let panel = NSOpenPanel()
        panel.title = tr("Importovat barevné téma iTerm2")
        panel.prompt = tr("Importovat")
        panel.allowedContentTypes = [UTType(filenameExtension: "itermcolors", conformingTo: .propertyList) ?? .data]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.importTheme(from: url) }
        catch { importError = error.localizedDescription }
    }
    private var appearanceSettings: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 16) {
            ApplicationAppearanceSettings(store: store)
            Divider()
            Text("Terminal profile").font(.headline)
            HStack(alignment: .top, spacing: 20) {
                ScrollViewReader { proxy in
                  ScrollView {
                   VStack(spacing: 4) {
                    ForEach(store.themes) { theme in
                        Button { store.themeID = theme.id } label: {
                            HStack(spacing: 8) {
                                Circle().fill(theme.accentColor).frame(width: 8, height: 8)
                                Text(theme.name).font(.system(size: 12, weight: .medium))
                                Spacer(minLength: 0)
                                if store.themeID == theme.id { Image(systemName: "checkmark").font(.system(size: 11)) }
                            }.padding(10).frame(maxWidth: .infinity).contentShape(Rectangle())
                                .background(store.themeID == theme.id ? store.applicationTheme.accentColor.opacity(0.15) : SwiftUI.Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }.buttonStyle(.plain).help(String(format: tr("Použít profil %@"), theme.name)).id(theme.id)
                    }
                   }
                  }.onChange(of: store.themeID) { id in proxy.scrollTo(id, anchor: .center) }
                }.frame(width: 175, height: 230)
                ThemePreview(theme: store.theme)
            }
            Text("Automatické zvýrazňování a jeho barvy upravíte v editoru profilu.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Upravit profil…") { showEditor = true }.help("Upravit název, písmo a barvy vybraného profilu.")
                Button("Importovat .itermcolors…") { chooseTheme() }.help("Načíst barevné téma iTerm2 ze souboru.")
                Button("Odebrat") { store.removeImportedTheme(store.themeID) }
                    .disabled(!store.importedThemes.contains(where: { $0.id == store.themeID })).help("Odebrat vlastní profil; původní soubor zůstane zachovaný.")
                Spacer()
                Link("Bezplatná témata ↗", destination: URL(string: "https://github.com/mbadolato/iTerm2-Color-Schemes/tree/master/schemes")!)
            }.font(.system(size: 12))
            Text("The terminal profile applies immediately to all open terminals. Application appearance is selected separately above.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer()
        }.padding(20)
        }
    }
}
