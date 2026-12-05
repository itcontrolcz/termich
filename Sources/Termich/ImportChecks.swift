import Foundation

func checkThemeImports(in directory: URL, check: (Bool, String) -> Void) {
    func color(_ hex: UInt32) -> [String: Any] {
        ["Red Component": Double((hex >> 16) & 255) / 255, "Green Component": Double((hex >> 8) & 255) / 255,
         "Blue Component": Double(hex & 255) / 255, "Alpha Component": 1.0, "Color Space": "sRGB"]
    }
    let source = ThemeCatalog.find("dracula")
    var fixture: [String: Any] = ["Background Color": color(source.background), "Foreground Color": color(source.foreground),
        "Cursor Color": color(0xFFFFFF), "Selection Color": color(source.selection)]
    for i in 0..<16 { fixture["Ansi \(i) Color"] = color(source.ansi[i]) }
    let suite = "GreenTermImportChecks." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    do {
        let xml = try PropertyListSerialization.data(fromPropertyList: fixture, format: .xml, options: 0)
        let url = directory.appendingPathComponent("Dracula.itermcolors")
        try xml.write(to: url)
        let store = Store(historyLocation: directory.appendingPathComponent("import-history.json"), startInitial: false, preferences: preferences)
        store.openDefaultShell()
        try store.importTheme(from: url)
        check(store.theme.ansi == source.ansi && store.theme.background == source.background && store.theme.foreground == source.foreground,
              "iTerm2 XML imports exact RGB palette")
        check(store.theme.name == "Dracula (2)" && store.theme.cursor == 0xFFFFFF && store.active?.terminal.caretColor == themeNSColor(0xFFFFFF),
              "Imported cursor and duplicate theme names are preserved")
        let reloaded = Store(historyLocation: directory.appendingPathComponent("import-history.json"), startInitial: false, preferences: preferences)
        check(reloaded.theme == store.theme && reloaded.importedThemes.count == 1, "Imported theme and selection survive restart")
        let importedID = store.themeID
        store.removeImportedTheme(importedID)
        let originalData = try Data(contentsOf: url)
        check(store.importedThemes.isEmpty && store.themeID == "homebrew" && originalData == xml,
              "Removing imported copy preserves original theme file")
        let binary = try PropertyListSerialization.data(fromPropertyList: fixture, format: .binary, options: 0)
        check(try ITermThemeImporter.decode(binary, name: "Binary").ansi == source.ansi, "Binary iTerm2 property lists import")
        var incomplete = fixture
        incomplete.removeValue(forKey: "Ansi 15 Color")
        let invalid = try PropertyListSerialization.data(fromPropertyList: incomplete, format: .xml, options: 0)
        try invalid.write(to: url)
        let previous = store.theme
        do { try store.importTheme(from: url); check(false, "Incomplete import rejected") }
        catch { check(store.theme == previous && store.importedThemes.isEmpty, "Invalid import leaves theme and library unchanged") }
        var p3 = fixture
        p3["Background Color"] = ["Red Component": 0.1, "Green Component": 0.2, "Blue Component": 0.3, "Color Space": "P3"]
        let p3data = try PropertyListSerialization.data(fromPropertyList: p3, format: .xml, options: 0)
        check(try ITermThemeImporter.decode(p3data, name: "P3").ansi.count == 16, "Display P3 themes convert to sRGB")
        let external = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("work/Dracula.itermcolors")
        if FileManager.default.fileExists(atPath: external.path) {
            let theme = try ITermThemeImporter.decode(Data(contentsOf: external), name: "Dracula upstream")
            check(theme.background == 0x282A36 && theme.ansi.count == 16 && theme.foreground == 0xF8F8F2, "Actual free iTerm2-Color-Schemes file imports")
        }
    } catch { check(false, "iTerm2 import checks: \(error.localizedDescription)") }
}
