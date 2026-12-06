import Foundation
import AppKit
import SwiftUI
import SwiftTerm

func checkThemes(in directory: URL, check: (Bool, String) -> Void) {
    let sample = Session(Connection(kind: "shell", target: "/bin/sh"))
    sample.terminal.feed(text: "\u{1b}[34mDocuments/\u{1b}[0m plain")
    check(sample.terminal.getTerminal().getCharData(col: 0, row: 0)?.attribute.fg == .ansi256(code: 4)
          && sample.terminal.getTerminal().getCharData(col: 12, row: 0)?.attribute.fg == .defaultColor,
          "ANSI blue directories retain palette index while plain output retains default text color")
    let suite = "TermichThemeChecks." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let store = Store(historyLocation: directory.appendingPathComponent("theme-history.json"), startInitial: false, preferences: preferences)
    store.open(Connection(kind: "shell", target: "/bin/sh"))
    let session = store.active!
    session.terminal.feed(text: "PRESERVE_THEME_OUTPUT")
    let cursor = session.terminal.getTerminal().getCursorLocation()
    var colorsOK = true
    for theme in ThemeCatalog.all {
        store.themeID = theme.id
        colorsOK = colorsOK && session.terminal.nativeBackgroundColor == themeNSColor(theme.background)
            && session.terminal.nativeForegroundColor == themeNSColor(theme.foreground)
            && session.terminal.caretColor == themeNSColor(theme.accent)
            && session.terminal.selectedTextBackgroundColor == themeNSColor(theme.selection)
            && theme.palette.count == 16
    }
    check(colorsOK && ThemeCatalog.all.allSatisfy { $0.ansi.count == 16 }, "All themes apply complete ANSI palettes and foreground/background")
    check(session.text.contains("PRESERVE_THEME_OUTPUT") && session.terminal.getTerminal().getCursorLocation() == cursor, "Theme changes preserve terminal content and cursor")
    store.themeID = "dracula"
    let reloaded = Store(historyLocation: directory.appendingPathComponent("theme-history.json"), startInitial: false, preferences: preferences)
    check(reloaded.themeID == "dracula", "Theme choice persists")
    store.open(Connection(kind: "shell", target: "/bin/sh"))
    check(store.active?.terminal.nativeBackgroundColor == themeNSColor(0x282A36), "New sessions inherit chosen theme")
    check(ThemeCatalog.find("missing").id == "homebrew", "Unknown theme falls back to Homebrew")

    let gallery = VStack(spacing: 16) {
        ForEach(0..<(ThemeCatalog.all.count / 2), id: \.self) { row in
            HStack(spacing: 16) {
                ThemePreview(theme: ThemeCatalog.all[row * 2])
                ThemePreview(theme: ThemeCatalog.all[row * 2 + 1])
            }
        }
    }.padding(24).frame(width: 1100, height: 1040).background(themeColor(0x15181D)).preferredColorScheme(.dark)
    let host = NSHostingView(rootView: gallery)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 1040), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    host.layoutSubtreeIfNeeded()
    let output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("outputs/Termich-temata.png")
    if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let png = bitmap.representation(using: .png, properties: [:]) { try? png.write(to: output) }
    }
    window.close()
}

func checkTerminalProtocols(check: (Bool, String) -> Void) {
    let view = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 900, height: 500))
    view.feed(text: "\u{1B}[5;10H\u{1B}[s\u{1B}[10;20H")
    let cursor = view.getTerminal().getCursorLocation()
    var unchanged = true
    for sequence in ["\u{1B}[=5u", "\u{1B}[>1u", "\u{1B}[<u", "\u{1B}[?u", "\u{1B}[>1s"] {
        view.feed(text: sequence)
        unchanged = unchanged && view.getTerminal().getCursorLocation() == cursor
    }
    check(unchanged, "Keyboard protocol sequences do not move or save cursor")
    view.feed(text: "\u{1B}[u")
    check(view.getTerminal().getCursorLocation() == (x: 9, y: 4), "Legacy cursor save/restore still works")
}
