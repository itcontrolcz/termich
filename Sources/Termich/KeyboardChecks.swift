import AppKit

func checkKeyboard(check: (Bool, String) -> Void) {
    let terminal = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
    var bytes: [UInt8] = []
    terminal.inputSink = { bytes += $0 }
    func key(_ text: String, _ flags: NSEvent.ModifierFlags, code: UInt16 = 8) {
        terminal.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!)
    }
    key("@", .option)
    check(bytes == Array("@".utf8), "Option character uses macOS keyboard layout")
    bytes = []
    key("@", [.option, .control])
    check(bytes == Array("@".utf8), "Czech layout Option-Control character reaches terminal unchanged")
    bytes = []
    key("c", .control)
    check(bytes == [3], "Control-C remains terminal interrupt")
    let board = NSPasteboard.general
    let saved = board.pasteboardItems?.map { item in item.types.compactMap { type in item.data(forType: type).map { (type, $0) } } } ?? []
    defer {
        board.clearContents()
        let items = saved.map { values -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in values { item.setData(data, forType: type) }
            return item
        }
        board.writeObjects(items)
    }
    terminal.feed(text: "COPY_@_žluťoučký")
    terminal.selectAll()
    bytes = []
    key("c", .command)
    check(board.string(forType: .string)?.contains("COPY_@_žluťoučký") == true && terminal.selectionActive && bytes.isEmpty, "Command-C copies Unicode selection without clearing it or sending input")
    board.clearContents()
    board.setString("@žluťoučký", forType: .string)
    key("v", .command)
    check(String(bytes: bytes, encoding: .utf8) == "@žluťoučký", "Command-V sends Unicode clipboard text")
    bytes = []
    terminal.feed(text: "\u{1b}[?2004h")
    key("v", .command)
    check(String(bytes: bytes, encoding: .utf8) == "\u{1b}[200~@žluťoučký\u{1b}[201~", "Paste respects shell bracketed paste mode")
}
