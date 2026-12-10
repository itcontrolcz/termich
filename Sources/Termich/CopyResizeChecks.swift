import AppKit

func checkCopyAfterResize(check: (Bool, String) -> Void) {
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 1400, height: 500))
    let terminal = view.getTerminal()
    terminal.resize(cols: 160, rows: 24)
    view.feed(text: "\u{1b}[?1049h")
    for row in 1...23 {
        view.feed(text: "\u{1b}[\(row);85H\(row % 10)││" + String(repeating: " ", count: 40) + "│ OTHER_PANEL │")
    }
    terminal.resize(cols: 80, rows: 24)
    view.feed(text: "\u{1b}[2J\u{1b}[H")
    let lines = ["; generated file, do not change!", "", "[default]", "", "listen = /var/run/php-fpm/$pool-fpm81.sock", "", "env[TMP] = /usr/local/www/$pool", "    indented = yes", "pattern = a│b | c", "", ";listen.group = www"]
    let expected = lines.joined(separator: "\n")
    view.feed(text: lines.joined(separator: "\r\n"))
    view.selectAll()
    let selected = view.getSelection() ?? ""
    check(selected == expected, "Copy after narrowing a full-screen editor excludes hidden old panel columns and preserves blank lines and indentation")
    if selected != expected { print("RESIZE_COPY_DEBUG " + selected.debugDescription) }
    terminal.resize(cols: 160, rows: 24)
    view.selectAll()
    check(view.getSelection() == expected, "Widening the editor does not resurrect stale panel cells")
    let board = NSPasteboard.general
    let saved = board.pasteboardItems?.map { item in item.types.compactMap { type in item.data(forType: type).map { (type, $0) } } } ?? []
    defer {
        board.clearContents()
        board.writeObjects(saved.map { values -> NSPasteboardItem in
            let item = NSPasteboardItem(); for (type, data) in values { item.setData(data, forType: type) }; return item
        })
    }
    view.copy(view)
    check(board.string(forType: .string) == expected, "Command copy writes only the editor's visible text to the clipboard")
}
