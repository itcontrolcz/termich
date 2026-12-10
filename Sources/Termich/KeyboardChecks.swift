import AppKit

func checkKeyboard(check: (Bool, String) -> Void) {
    let terminal = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
    var bytes: [UInt8] = []
    terminal.inputSink = { bytes += $0 }
    func key(_ text: String, _ flags: NSEvent.ModifierFlags, code: UInt16 = 8) {
        terminal.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!)
    }
    key("\u{f702}", .option, code: 123)
    key("\u{f703}", .option, code: 124)
    check(bytes == Array("\u{1b}b\u{1b}f".utf8), "Option arrows send backward/forward word sequences without affecting printable Option input")
    bytes = []
    key("@", .option)
    check(bytes == Array("@".utf8), "Option character uses macOS keyboard layout")
    bytes = []
    key("@", [.option, .control])
    check(bytes == Array("@".utf8), "Czech layout Option-Control character reaches terminal unchanged")
    bytes = []
    key("c", .control)
    check(bytes == [3], "Control-C remains terminal interrupt")
    terminal.feed(text: (1...300).map { "LINE_\($0)\r\n" }.joined())
    let bottom = terminal.getTerminal().getTopVisibleRow()
    bytes = []
    key("\u{f729}", .function, code: 115)
    check(terminal.getTerminal().getTopVisibleRow() == 0 && bytes.isEmpty, "Home or Fn-Left jumps to the first scrollback row without shell input")
    key("\u{f72b}", .function, code: 119)
    check(terminal.getTerminal().getTopVisibleRow() == bottom && bytes.isEmpty, "End or Fn-Right jumps to live output without shell input")
    key("\u{f729}", .function, code: 123)
    let fnTop = terminal.getTerminal().getTopVisibleRow()
    key("\u{f72b}", .function, code: 124)
    check(fnTop == 0 && terminal.getTerminal().getTopVisibleRow() == bottom && bytes.isEmpty,
          "Fn-arrow navigation is recognized by translated Home/End characters as well as dedicated key codes")
    terminal.feed(text: "\u{1b}[?1049h")
    key("\u{f729}", .function, code: 115)
    key("\u{f72b}", .function, code: 119)
    check(bytes == Array("\u{1b}[H\u{1b}[F".utf8), "Full-screen applications receive Home and End instead of history scrolling")
    bytes = []
    terminal.feed(text: "\u{1b}[?1h")
    key("\u{f729}", .function, code: 115)
    key("\u{f72b}", .function, code: 119)
    check(bytes == Array("\u{1b}OH\u{1b}OF".utf8), "Home and End honor application cursor mode")
    bytes = []
    key("\u{f729}", [.control, .function], code: 123)
    key("\u{f72b}", [.control, .function], code: 124)
    key("\u{f72c}", [.control, .function], code: 126)
    key("\u{f72d}", [.control, .function], code: 125)
    check(bytes == Array("\u{1b}[1;5H\u{1b}[1;5F\u{1b}[5;5~\u{1b}[6;5~".utf8), "Control-Fn Home/End/Page keys send xterm navigation instead of Control-translated Unicode")
    bytes = []
    key("\u{f729}", [.option, .function], code: 123)
    key("\u{f72b}", [.option, .function], code: 124)
    check(bytes == Array("\u{1b}[1;3H\u{1b}[1;3F".utf8), "Option-Fn Home/End remain navigation rather than word arrows")
    terminal.feed(text: "\u{1b}[?1049l\u{1b}[?1l\u{1b}[2J\u{1b}[H")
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


func checkMouseSelection(check: (Bool, String) -> Void) {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let terminal = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
    window.contentView = terminal
    // Keep hardware modifier state independent of the user's concurrent keyboard use.
    terminal.mouseModifierFlags = { [] }
    defer { window.close() }
    var bytes: [UInt8] = []
    terminal.inputSink = { bytes += $0 }
    let board = NSPasteboard.general
    let saved = board.pasteboardItems?.map { item in item.types.compactMap { type in item.data(forType: type).map { (type, $0) } } } ?? []
    defer {
        board.clearContents()
        board.writeObjects(saved.map { values -> NSPasteboardItem in
            let item = NSPasteboardItem(); for (type, data) in values { item.setData(data, forType: type) }; return item
        })
    }
    let width = terminal.font.advancement(forGlyph: terminal.font.glyph(withName: "W")).width
    let height = terminal.getOptimalFrameSize().height / CGFloat(terminal.getTerminal().rows)
    func event(_ type: NSEvent.EventType, _ col: Int, row: Int = 0, clicks: Int = 1, flags: NSEvent.ModifierFlags = []) -> NSEvent {
        let point = terminal.convert(NSPoint(x: (CGFloat(col) + 0.1) * width, y: terminal.bounds.height - (CGFloat(row) + 0.5) * height), to: nil)
        return NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: clicks, pressure: 1)!
    }
    terminal.feed(text: (1...200).map { "HISTORY_\($0)\r\n" }.joined() + "\u{1b}[HCOPY_TEXT plain")
    check(terminal.getTerminal().getTopVisibleRow() > 0, "Mouse selection fixture contains scrollback")
    terminal.mouseDown(with: event(.leftMouseDown, 0))
    terminal.mouseDragged(with: event(.leftMouseDragged, 9))
    terminal.mouseUp(with: event(.leftMouseUp, 9))
    check(terminal.getSelection() == "COPY_TEXT", "Single drag selects from mouse-down in a live terminal with scrollback")
    let copyKey = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "c", charactersIgnoringModifiers: "c", isARepeat: false, keyCode: 8)!
    bytes = []
    check(terminal.performKeyEquivalent(with: copyKey) && board.string(forType: .string) == "COPY_TEXT" && bytes.isEmpty, "Real responder Command-C copies the dragged range without terminal input")
    terminal.scroll(toPosition: 0)
    terminal.mouseDown(with: event(.leftMouseDown, 1, clicks: 2))
    terminal.mouseUp(with: event(.leftMouseUp, 1, clicks: 2))
    check(terminal.getSelection()?.contains("HISTORY_1") == true, "Double click selects the displayed word in scrollback without doubling its offset")
    terminal.feed(text: "\u{1b}[?1049h\u{1b}[?1002h\u{1b}[?1006h\u{1b}[HCOPY_TEXT app")
    bytes = []
    terminal.mouseDown(with: event(.leftMouseDown, 0))
    terminal.mouseUp(with: event(.leftMouseUp, 0))
    check(!bytes.isEmpty, "Ordinary application mouse clicks still reach MC/editor mouse reporting")
    bytes = []
    terminal.mouseDown(with: event(.leftMouseDown, 0, flags: .shift))
    terminal.mouseDragged(with: event(.leftMouseDragged, 9, flags: .shift))
    terminal.mouseUp(with: event(.leftMouseUp, 9, flags: .shift))
    check(!bytes.isEmpty, "Shift mouse gestures remain available to the running application")
    bytes = []
    terminal.mouseDown(with: event(.leftMouseDown, 0, flags: .function))
    terminal.mouseDragged(with: event(.leftMouseDragged, 9))
    terminal.mouseUp(with: event(.leftMouseUp, 9))
    terminal.copy(terminal)
    check(terminal.getSelection() == "COPY_TEXT" && board.string(forType: .string) == "COPY_TEXT" && bytes.isEmpty, "Fn-drag selects and copies inside mouse-aware full-screen applications without sending mouse input")
    window.makeKeyAndOrderFront(nil)
    let fnDown = NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: .function, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 63)!
    terminal.flagsChanged(with: fnDown)
    bytes = []
    terminal.mouseDown(with: event(.leftMouseDown, 0))
    terminal.mouseDragged(with: event(.leftMouseDragged, 9))
    terminal.mouseUp(with: event(.leftMouseUp, 9))
    terminal.copy(terminal)
    check(terminal.getSelection() == "COPY_TEXT" && board.string(forType: .string) == "COPY_TEXT" && bytes.isEmpty, "Fn state from keyboard events also selects in MC when mouse events omit the Fn modifier")
    let fnUp = NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 63)!
    terminal.flagsChanged(with: fnUp)
    terminal.mouseModifierFlags = { .function }
    bytes = []
    terminal.mouseDown(with: event(.leftMouseDown, 0))
    terminal.mouseDragged(with: event(.leftMouseDragged, 9))
    terminal.mouseUp(with: event(.leftMouseUp, 9))
    check(terminal.getSelection() == "COPY_TEXT" && bytes.isEmpty,
          "System Fn state also selects locally when both mouse and keyboard events omit Fn")
    terminal.mouseModifierFlags = { [] }
    let menu = terminal.menu(for: event(.rightMouseDown, 3))
    check(menu?.items.first?.action == #selector(terminal.copy(_:)) && terminal.getSelection() == "COPY_TEXT", "Opening the Copy context menu preserves selection")
}

func checkSelectionAutoScroll(check: (Bool, String) -> Void) {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
    view.mouseModifierFlags = { [] }
    var heldButtons = 1
    view.selectionMouseButtons = { heldButtons }
    window.contentView = view
    defer { window.close() }
    var bytes: [UInt8] = []
    view.inputSink = { bytes += $0 }
    view.feed(text: (1...300).map { "DRAG_ROW_\($0)\r\n" }.joined())
    let width = view.font.advancement(forGlyph: view.font.glyph(withName: "W")).width
    let height = view.getOptimalFrameSize().height / CGFloat(view.getTerminal().rows)
    func event(_ type: NSEvent.EventType, row: Int, col: Int = 16, flags: NSEvent.ModifierFlags = []) -> NSEvent {
        let point = view.convert(NSPoint(x: CGFloat(col) * width, y: view.bounds.height - (CGFloat(row) + 0.5) * height), to: nil)
        return NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    func wait() { RunLoop.current.run(until: Date().addingTimeInterval(0.18)) }
    view.scroll(toPosition: 0.5)
    let original = view.getTerminal().getTopVisibleRow()
    view.mouseDown(with: event(.leftMouseDown, row: 10))
    view.mouseDragged(with: event(.leftMouseDragged, row: -2))
    wait()
    let upper = view.getTerminal().getTopVisibleRow()
    check(upper < original && view.getSelection()?.contains("DRAG_ROW_\(original + 11)") == true,
          "Holding a selection above the terminal scrolls upward and extends the original selection without more mouse events")
    view.mouseDragged(with: event(.leftMouseDragged, row: 10))
    let inside = view.getTerminal().getTopVisibleRow()
    wait()
    check(view.getTerminal().getTopVisibleRow() == inside, "Selection autoscroll stops when the pointer returns inside the terminal")
    view.mouseDragged(with: event(.leftMouseDragged, row: -2))
    heldButtons = 0 // Simulate a release whose mouseUp event never reaches the view.
    let lostRelease = view.getTerminal().getTopVisibleRow()
    wait()
    check(view.getTerminal().getTopVisibleRow() == lostRelease,
          "Physical button release stops selection autoscroll even when mouseUp is lost")
    heldButtons = 1
    view.mouseUp(with: event(.leftMouseUp, row: 10))
    view.scroll(toPosition: 0.5)
    let middle = view.getTerminal().getTopVisibleRow()
    view.mouseDown(with: event(.leftMouseDown, row: 5, col: 0))
    view.mouseDragged(with: event(.leftMouseDragged, row: view.getTerminal().rows + 2))
    wait()
    let lower = view.getTerminal().getTopVisibleRow()
    check(lower > middle && view.getSelection()?.contains("DRAG_ROW_\(middle + 6)") == true,
          "Holding a selection below the terminal scrolls downward and keeps the anchor")
    view.mouseUp(with: event(.leftMouseUp, row: view.getTerminal().rows + 2))
    let released = view.getTerminal().getTopVisibleRow()
    wait()
    check(view.getTerminal().getTopVisibleRow() == released && bytes.isEmpty,
          "Releasing the mouse stops autoscroll without sending any shell input")
    view.feed(text: "\u{1b}[?1002h\u{1b}[?1006h")
    view.scroll(toPosition: 0.5)
    let fnStart = view.getTerminal().getTopVisibleRow()
    view.mouseDown(with: event(.leftMouseDown, row: 5, flags: .function))
    view.mouseDragged(with: event(.leftMouseDragged, row: -2))
    wait()
    check(view.getTerminal().getTopVisibleRow() < fnStart && bytes.isEmpty,
          "Fn selection autoscroll also works with mouse reporting enabled and does not send application mouse events")
    _ = view.resignFirstResponder()
    let resigned = view.getTerminal().getTopVisibleRow()
    wait()
    check(view.getTerminal().getTopVisibleRow() == resigned, "Losing terminal focus cancels the selection scrolling timer")
    view.mouseUp(with: event(.leftMouseUp, row: -2))
    view.feed(text: "\u{1b}[?1049h\u{1b}[HMC_VISIBLE_TEXT")
    view.mouseDown(with: event(.leftMouseDown, row: 0, col: 0, flags: .function))
    view.mouseDragged(with: event(.leftMouseDragged, row: view.getTerminal().rows + 8))
    wait()
    view.mouseUp(with: event(.leftMouseUp, row: view.getTerminal().rows + 8))
    check(view.getTerminal().getTopVisibleRow() == 0 && bytes.isEmpty && view.getSelection()?.contains("TEXT") == true,
          "Full-screen selection stays within available rows and never scrolls MC by injecting keys or mouse input")
}
