import AppKit
@_spi(TermichInput) import SwiftTerm

func checkTerminalLinks(check: (Bool, String) -> Void) {
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 900, height: 400))
    let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = view
    defer { window.contentView = nil; window.close() }
    var links: [String] = [], parameters: [[String:String]] = [], bytes: [UInt8] = []
    view.linkActivated = { link, params in links.append(link); parameters.append(params) }
    view.inputSink = { bytes += $0 }; view.mouseModifierFlags = { [] }
    let width = view.font.advancement(forGlyph: view.font.glyph(withName: "W")).width
    let height = view.getOptimalFrameSize().height / CGFloat(view.getTerminal().rows)
    func event(_ type: NSEvent.EventType, col: Int, row: Int = 0, command: Bool = true) -> NSEvent {
        let point = view.convert(NSPoint(x: (CGFloat(col) + 0.1) * width, y: view.bounds.height - (CGFloat(row) + 0.5) * height), to: nil)
        return NSEvent.mouseEvent(with: type, location: point, modifierFlags: command ? .command : [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    func click(col: Int, row: Int = 0, command: Bool = true) {
        view.mouseDown(with: event(.leftMouseDown, col: col, row: row, command: command))
        view.mouseUp(with: event(.leftMouseUp, col: col, row: row, command: command))
    }
    func display(_ text: String) { view.feed(text: "\u{1b}[2J\u{1b}[H" + text); links = []; parameters = []; bytes = [] }
    let examples = ["http://localhost:5173/", "http://127.0.0.1:62416", "http://[::1]:5173/", "https://example.test/a%20b?q=x&n=2#top", "https://example.test/a;b", "https://example.test/a_(b)"]
    for mouseAware in [false, true] {
        if mouseAware { view.feed(text: "\u{1b}[?1049h\u{1b}[?1002h\u{1b}[?1006h") }
        for url in examples {
            display("before (" + url + ") after")
            click(col: 12)
            check(links == [url] && bytes.isEmpty, "Cmd-click opens the complete URL without terminal input: \(url), mouse mode: \(mouseAware)")
            links = []; click(col: 12, command: false)
            check(links.isEmpty, "Plain click never opens a URL")
        }
        display("příliš 😀 http://localhost:5173/ konec"); click(col: 18)
        check(links == ["http://localhost:5173/"] && bytes.isEmpty, "Cmd-click accounts for Unicode and wide glyphs before a URL")
        let wrapped = "https://example.test/" + String(repeating: "path/", count: 40) + "end"
        display("before " + wrapped + " after"); click(col: 5, row: 1)
        check(links == [wrapped] && bytes.isEmpty, "Cmd-click recognizes a URL across soft-wrapped screen rows")
        display("\u{1b}]8;id=dev;https://example.test/a;b\u{1b}\\label\u{1b}]8;;\u{1b}\\")
        click(col: 2)
        check(links == ["https://example.test/a;b"] && parameters.first?["id"] == "dev" && bytes.isEmpty, "Explicit OSC links preserve parameters and semicolons")
        display("before http://localhost:5173/ after")
        view.mouseDown(with: event(.leftMouseDown, col: 10))
        view.mouseDragged(with: event(.leftMouseDragged, col: 13))
        view.mouseUp(with: event(.leftMouseUp, col: 13))
        check(links.isEmpty && bytes.isEmpty, "Cmd-drag cancels link activation without sending mouse packets")
        display("plain text javascript:alert(1)"); click(col: 14)
        check(links.isEmpty, "Plain text outside a web URL is not opened")
    }
    view.feed(text: "\u{1b}[?1049l")
    display("http://localhost:5173/\r\n" + (1...80).map { "line \($0)\r\n" }.joined())
    view.scroll(toPosition: 0); click(col: 9)
    check(links == ["http://localhost:5173/"], "Cmd-click resolves links in historical output rather than the live cursor row")
}

func checkOutputScrollAnchor(check: (Bool, String) -> Void) {
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 900, height: 400))
    let t = view.getTerminal()
    view.feed(text: (0..<120).map { "ANCHOR_\($0)\r\n" }.joined())
    view.performScroll(ScrollRequest(amount: -30))
    let row = t.getTopVisibleRow(), text = t.getLine(row: 0)?.translateToString(trimRight: true)
    for i in 120..<220 { view.feed(text: "ANCHOR_\(i)\r\n") }
    check(t.getTopVisibleRow() == row && t.getLine(row: 0)?.translateToString(trimRight: true) == text, "Incoming output preserves both the scrollback position and the visible text after wheel scrolling")
    view.scroll(toPosition: 0.25)
    let scrollbarRow = t.getTopVisibleRow()
    view.feed(text: "MORE_OUTPUT\r\n")
    check(t.getTopVisibleRow() == scrollbarRow, "Scrollbar position remains anchored while output arrives")
    view.scroll(toPosition: 1)
    let bottom = t.getTopVisibleRow()
    view.feed(text: "FOLLOW_OUTPUT\r\n")
    check(t.getTopVisibleRow() == bottom + 1, "Returning to the end resumes following new output")
    view.feed(text: "\u{1b}[?1049hALT\r\n\u{1b}[?1049l")
    check(t.getTopVisibleRow() == bottom + 1, "Alternate-screen applications preserve normal scrollback on return")
    let stream = TerminalSurface(frame: view.frame)
    stream.startProcess(executable: "/bin/sh", args: ["-c", "i=0; while [ $i -lt 140 ]; do printf 'STREAM_%s\\n' $i; i=$((i+1)); sleep 0.01; done; sleep 1"])
    defer { stream.terminateProcess() }
    func wait(_ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(4)
        while !condition() && Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
        return condition()
    }
    let ready = wait { stream.getTerminal().getTopVisibleRow() > 25 }
    stream.performScroll(ScrollRequest(amount: -15))
    let initial = stream.getTerminal().getTopVisibleRow()
    let first = stream.getTerminal().getLine(row: 0)?.translateToString(trimRight: true)
    let cursor = stream.getTerminal().historyCursorRow
    let continued = wait { stream.getTerminal().historyCursorRow > cursor + 25 }
    check(ready && continued && stream.getTerminal().getTopVisibleRow() == initial && stream.getTerminal().getLine(row: 0)?.translateToString(trimRight: true) == first, "Actual streaming PTY output continues without pulling a historical viewport to the bottom")
}

func runLinksAndScrollChecks() -> Never {
    _ = NSApplication.shared
    var failures = 0
    func check(_ ok: Bool, _ label: String) { print("\(ok ? "PASS" : "FAIL") \(label)"); if !ok { failures += 1 } }
    checkTerminalLinks(check: check); checkOutputScrollAnchor(check: check)
    exit(failures == 0 ? 0 : 1)
}
