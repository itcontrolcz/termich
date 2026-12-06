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
    let listings = [
        "drwxr-xr-x  3 root wheel 512 Dec  6 12:35 .config",
        "drwxr-xr-x@ 2 me staff 64 Mar 20 2026 Moje složky",
        "drwxr-xr-x 2 me me 4096 2026-12-06 12:35 Projects",
        "drwxr-xr-x 2 me me 4096 2026-12-06 12:35:10 +0100 Projects"
    ]
    let names = [".config", "Moje složky", "Projects", "Projects"]
    check(zip(listings, names).allSatisfy { text, name in
        guard let range = DirectoryHighlight.nameRange(in: text) else { return false }
        return (text as NSString).substring(with: range) == name
    }, "Client directory highlighting recognizes BSD and GNU long listings including Unicode names")
    check(["-rw-r--r-- 1 root wheel 42 Dec 6 12:35 file", "Documents Projects", "root@host:~ # ls", "drwxr-xr-x incomplete"].allSatisfy { DirectoryHighlight.nameRange(in: $0) == nil }, "Client directory highlighting leaves files, prompts and ambiguous output untouched")
    let rendered = Session(Connection(kind: "shell", target: "/bin/sh"))
    rendered.terminal.feed(text: listings[0])
    func bluePixels(_ enabled: Bool) -> Int {
        let view = rendered.terminal
        view.highlightDirectories = enabled
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: 650, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return 0 }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.cgContext.textMatrix = .identity
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()
        guard let data = bitmap.bitmapData else { return 0 }
        var count = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let offset = y * bitmap.bytesPerRow + x * 4
                if data[offset + 2] > 170 && Int(data[offset + 2]) > Int(data[offset]) + 50 && Int(data[offset + 2]) > Int(data[offset + 1]) + 30 { count += 1 }
            }
        }
        return count
    }
    check(bluePixels(true) > 5 && bluePixels(false) == 0, "Native renderer highlights plain SSH-style directory names and honors disabling")
    check(rendered.terminal.getTerminal().getCharData(col: 0, row: 0)?.attribute.fg == .defaultColor,
          "Client highlighting never rewrites terminal contents or application attributes")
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
