import AppKit
import SwiftUI

struct PromptChoice: Identifiable, Equatable {
    let id: String
    let name: String
}

enum PromptCatalog {
    static let builtins = [PromptChoice(id: "system", name: "Konfigurace shellu"), PromptChoice(id: "classic", name: "Classic"), PromptChoice(id: "git", name: "Git"), PromptChoice(id: "two-line", name: "Dva řádky")]
    static func ohMyZshRoot(environment: [String: String] = ProcessInfo.processInfo.environment, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL? {
        let paths = [environment["ZSH"], home.appendingPathComponent(".oh-my-zsh").path].compactMap { $0 }
        return paths.map { URL(fileURLWithPath: $0) }.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("oh-my-zsh.sh").path) }
    }
    static func themes(root: URL?, custom: String? = ProcessInfo.processInfo.environment["ZSH_CUSTOM"]) -> [PromptChoice] {
        guard let root else { return [] }
        let directories = [custom.map { URL(fileURLWithPath: $0) } ?? root.appendingPathComponent("custom"), root].map { $0.appendingPathComponent("themes") }
        var names = Set<String>()
        for directory in directories {
            for file in (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey])) ?? [] {
                guard file.pathExtension == "zsh-theme", (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                names.insert(file.deletingPathExtension().lastPathComponent)
            }
        }
        return names.sorted().map { PromptChoice(id: "omz:" + $0, name: $0) }
    }
    static var installed: [PromptChoice] { themes(root: ohMyZshRoot()) }
}

struct PromptSettings: View {
    @ObservedObject var store: Store
    private var installed: [PromptChoice] { PromptCatalog.installed }
    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 12) {
            Text("Vzhled příkazového řádku (zsh)").font(.headline)
            Picker("Vzhled promptu", selection: $store.promptStyle) {
                ForEach(PromptCatalog.builtins) { choice in Text(LocalizedStringKey(choice.name)).tag(choice.id) }
                ForEach(installed) { choice in Text("Oh My Zsh · " + choice.name).tag(choice.id) }
            }.help("Vybrat vícebarevný prompt pro nová místní spojení zsh.")
            if URL(fileURLWithPath: store.defaultShell).lastPathComponent != "zsh" {
                HStack {
                    Text("Výchozí shell není zsh.").font(.caption)
                    Button("Použít zsh") { store.preferredShell = ShellCatalog.choices.first { $0.name == "zsh" && $0.available }?.path ?? "/bin/zsh" }
                        .help("Nastavit zsh pro nové místní terminály.")
                }
            }
            PromptPreview(style: store.promptStyle, theme: store.theme, fontName: store.fontName, fontSize: store.fontSize)
            Text("Použije se v nových místních relacích zsh. Otevřená spojení a vzdálené SSH relace pokračují beze změny. Soubor ~/.zshrc se nepřepisuje.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if installed.isEmpty {
                Text("Oh My Zsh nebyl nalezen. Vestavěné prompty fungují i bez něj.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Některá témata Oh My Zsh vyžadují Nerd Font. Písmo zvolíš v editoru profilu.").font(.caption).foregroundStyle(.secondary)
            }
            Text("Barvy promptu vycházejí z vybraného barevného profilu terminálu.").font(.caption).foregroundStyle(.secondary)
            Link("Témata Oh My Zsh ↗", destination: URL(string: "https://github.com/ohmyzsh/ohmyzsh/wiki/Themes")!)
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct PromptPreview: View {
    let style: String
    let theme: TerminalTheme
    var fontName = ""
    var fontSize: Double = 14
    private var contextLine: Text {
        let user = Text("me@mac ").foregroundColor(themeColor(theme.ansi[2]))
        let directory = Text("~/Projects/termich ").foregroundColor(themeColor(theme.ansi[4]))
        let git = Text(style == "classic" ? "" : "git:(main) ").foregroundColor(themeColor(theme.ansi[5]))
        return user + directory + git
    }
    private var commandLine: Text {
        Text("❯ ").foregroundColor(themeColor(theme.ansi[2])) + Text("git status").foregroundColor(theme.foregroundColor)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("NÁHLED").font(.caption).foregroundStyle(theme.accentColor)
            if style == "system" {
                Text("Zachovat prompt nastavený v shellu").foregroundStyle(theme.foregroundColor)
            } else if style.hasPrefix("omz:") {
                Text("Oh My Zsh · " + String(style.dropFirst(4))).foregroundStyle(theme.foregroundColor)
                Text("Přesný vzhled určuje vybrané téma Oh My Zsh.").font(.caption).foregroundStyle(theme.foregroundColor.opacity(0.7))
            } else if style == "two-line" {
                contextLine
                commandLine
            } else {
                contextLine + commandLine
            }
        }.font(.custom(TerminalFonts.resolve(theme.fontName ?? fontName, theme.fontSize ?? fontSize).fontName, size: theme.fontSize ?? fontSize))
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(theme.backgroundColor).cornerRadius(8)
    }
}
