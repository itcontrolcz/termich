import AppKit

func checkIndependentThemes(in directory: URL, check: (Bool, String) -> Void) {
    let suite = "TermichIndependentThemes." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    preferences.set("nord", forKey: "themeID")
    let location = directory.appendingPathComponent("independent-themes.json")
    let store = Store(historyLocation: location, startInitial: false, preferences: preferences)
    check(store.applicationThemeID.isEmpty && store.applicationTheme.id == "nord", "Earlier preferences keep application appearance linked to the terminal profile")
    store.themeID = "homebrew"
    check(store.applicationTheme.id == "homebrew", "Linked application appearance follows terminal profile changes")
    store.open(Connection(kind: "shell", target: "/bin/sh"))
    let view = store.active!.terminal
    view.feed(text: "PRESERVE_SEPARATE_THEME_OUTPUT")
    let cursor = view.getTerminal().getCursorLocation()
    let foreground = view.nativeForegroundColor, background = view.nativeBackgroundColor
    let font = view.font
    store.applicationThemeID = "nord"
    check(store.applicationTheme.id == "nord" && store.theme.id == "homebrew"
          && view.nativeForegroundColor == foreground && view.nativeBackgroundColor == background && view.font == font,
          "Nord application with Homebrew terminal changes no terminal colors or font")
    check(store.active!.text.contains("PRESERVE_SEPARATE_THEME_OUTPUT") && view.getTerminal().getCursorLocation() == cursor,
          "Application appearance changes preserve terminal output and cursor")
    store.themeID = "dracula"
    check(store.applicationTheme.id == "nord" && view.nativeBackgroundColor == themeNSColor(ThemeCatalog.find("dracula").background),
          "Changing the terminal profile leaves the independent application appearance intact")
    store.themeID = "homebrew"
    let reloaded = Store(historyLocation: location, startInitial: false, preferences: preferences)
    check(reloaded.applicationThemeID == "nord" && reloaded.themeID == "homebrew", "Independent appearance choices survive restart")
    reloaded.open(Connection(kind: "shell", target: "/bin/sh"))
    check(reloaded.active?.terminal.nativeBackgroundColor == themeNSColor(ThemeCatalog.find("homebrew").background), "New terminals inherit terminal colors instead of application colors")
    do {
        try store.saveProfile(store.makeProfileDraft())
        let id = store.themeID
        store.applicationThemeID = id; store.themeID = "homebrew"
        check(store.applicationTheme.id == id, "Imported and custom profiles can also style the application")
        store.removeImportedTheme(id)
        check(store.applicationThemeID.isEmpty && store.applicationTheme.id == "homebrew", "Removing the selected application profile restores linked appearance safely")
    } catch { check(false, "Independent custom theme: \(error)") }
    preferences.set("missing-theme", forKey: "applicationThemeID")
    let invalid = Store(historyLocation: location, startInitial: false, preferences: preferences)
    check(invalid.applicationThemeID.isEmpty && invalid.applicationTheme == invalid.theme, "An unknown application theme falls back to the terminal profile")
}
