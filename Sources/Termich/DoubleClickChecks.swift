import AppKit

func checkTokenDoubleClick(check: (Bool, String) -> Void) {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 900, height: 400))
    view.mouseModifierFlags = { [] }
    window.contentView = view
    defer { window.close() }
    var bytes: [UInt8] = []
    view.inputSink = { bytes += $0 }
    let width = view.font.advancement(forGlyph: view.font.glyph(withName: "W")).width
    let height = view.getOptimalFrameSize().height / CGFloat(view.getTerminal().rows)
    func doubleClick(col: Int, row: Int = 0, flags: NSEvent.ModifierFlags = .function) {
        let point = view.convert(NSPoint(x: (CGFloat(col) + 0.1) * width, y: view.bounds.height - (CGFloat(row) + 0.5) * height), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 2, pressure: 1)!
            if type == .leftMouseDown { view.mouseDown(with: event) } else { view.mouseUp(with: event) }
        }
    }
    func display(_ text: String) { view.feed(text: "\u{1b}[2J\u{1b}[H" + text); bytes = [] }
    let examples = ["36.231.219.172", "2001:db8::1", "phpbb.cz", "server-01.itcontrol.cz",
                    "/var/log/nginx/access.log", "C:\\Users\\Michal\\logs.txt", "info@itcontrol.cz",
                    "https://example.cz/a-b?q=one&n=2#top", "žluťoučký_soubor.txt"]
    for mouseAware in [false, true] {
        if mouseAware { view.feed(text: "\u{1b}[?1049h\u{1b}[?1002h\u{1b}[?1006h") }
        var allSelected = true
        for token in examples {
            display("before " + token + " after")
            // Every cell, including punctuation, must produce the same selection.
            for offset in 0..<token.count {
                doubleClick(col: 7 + offset)
                allSelected = allSelected && view.getSelection() == token && bytes.isEmpty
            }
        }
        check(allSelected, mouseAware
              ? "Fn-double-click selects complete IPs, hosts, paths, email and URLs on every character inside MC mouse mode"
              : "Fn-double-click selects complete IPs, hosts, paths, email and URLs on every character in the shell")
    }
    display("\"36.231.219.172\",next")
    doubleClick(col: 3)
    check(view.getSelection() == "36.231.219.172", "Token selection excludes surrounding quotes, commas and adjacent fields")
    display("first\r\nsecond")
    doubleClick(col: 1)
    check(view.getSelection() == "first", "Double-click does not join tokens across a hard line break")
    display("[alpha beta]")
    doubleClick(col: 0)
    check(view.getSelection() == "[alpha beta]", "Double-click on a bracket preserves balanced expression selection")
    display(";")
    doubleClick(col: 0)
    check(view.getSelection() == ";", "Double-click on standalone punctuation selects that character")
    let token = "https://example.cz/" + String(repeating: "some-path/", count: 16) + "file.txt"
    display("before " + token + " after")
    doubleClick(col: 5, row: 1)
    check(view.getSelection() == token && bytes.isEmpty, "Fn-double-click selects a complete URL across soft-wrapped rows without input to MC")
    let board = NSPasteboard.general
    let saved = board.pasteboardItems?.map { item in item.types.compactMap { type in item.data(forType: type).map { (type, $0) } } } ?? []
    defer {
        board.clearContents()
        board.writeObjects(saved.map { values in
            let item = NSPasteboardItem()
            for (type, data) in values { item.setData(data, forType: type) }
            return item
        })
    }
    view.copy(view)
    check(board.string(forType: .string) == token && bytes.isEmpty, "Copy transfers the complete Fn-double-click selection without wrapped newlines")
}
