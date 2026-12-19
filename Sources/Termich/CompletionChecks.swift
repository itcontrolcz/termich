import AppKit
import SwiftUI

func checkCompletion(in directory: URL, check: (Bool, String) -> Void) {
    let merged = CommandSuggestion.unique([
        CommandSuggestion(value: "ssh atlatest ", detail: "SSH config"),
        CommandSuggestion(value: "ssh atlatest", detail: "Command history"),
        CommandSuggestion(value: "ssh atlatest -p2222", detail: "Command history"),
        CommandSuggestion(value: "ssh Atlatest", detail: "Command history")
    ], matching: "ssh ")
    check(merged.count == 3 && merged.first?.detail == "SSH config" && merged.contains { $0.value == "ssh atlatest -p2222" },
          "Suggestions merge identical commands across config and history while preserving distinct ports and case")
    check(CommandSuggestion.identity("echo escaped\\ ") != CommandSuggestion.identity("echo escaped\\"), "Suggestion identity preserves escaped trailing spaces")
    check(TerminalCompletion.draft("me@host ~ % ssh h") == "ssh h", "Completion reads an echoed shell prompt")
    check(TerminalCompletion.draft("Password: secret") == nil && TerminalCompletion.draft("me@host ~ %  private") == nil, "Completion rejects password input and private leading-space commands")
    check(!CommandSuggestion.safe("ssh host\nrm file") && CommandSuggestion.safe("ssh user@host -p 2222"), "Completion never injects a newline or control character")
    let area = CGSize(width: 800, height: 600)
    let top = CGRect(x: 0, y: 30, width: 800, height: 24)
    let bottom = CGRect(x: 0, y: 570, width: 800, height: 24)
    let nearMiddle = CGRect(x: 0, y: 275, width: 800, height: 24)
    let frames = [top, bottom, nearMiddle].compactMap { CompletionLayout.frame(in: area, line: $0, count: 40) }
    check(frames.count == 3 && zip(frames, [top, bottom, nearMiddle]).allSatisfy { !$0.intersects($1) && CGRect(origin: .zero, size: area).contains($0) }, "Suggestions stay inside the terminal and never cover the cursor row")
    check(frames[0].minY > top.maxY && frames[1].maxY < bottom.minY, "Suggestions open below a top prompt and above a bottom prompt")
    check(CompletionLayout.frame(in: CGSize(width: 400, height: 70), line: CGRect(x: 0, y: 25, width: 400, height: 24), count: 10) == nil, "Suggestions hide when neither side has safe space")
    let terminal = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 900, height: 400))
    let window = NSWindow(contentRect: terminal.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = terminal; window.makeKeyAndOrderFront(nil); window.makeFirstResponder(terminal)
    defer { window.contentView = nil; window.close() }
    let model = terminal.completion
    model.enabled = { true }
    var bytes: [UInt8] = []
    terminal.inputSink = { bytes += $0 }
    func key(_ code: UInt16, _ text: String, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
    }
    terminal.feed(text: "me@host ~ % ss")
    let suggestions = [CommandSuggestion(value: "ssh ", detail: "SSH"), CommandSuggestion(value: "sshd ", detail: "SSH daemon")]
    func show() { model.present(suggestions, for: "ss"); bytes = [] }
    show()
    check(!model.navigating && !model.handle(key(36, "\r")) && bytes.isEmpty, "Enter stays with the typed command until suggestions are entered explicitly")
    check(!model.handle(key(126, "\u{f700}")) && bytes.isEmpty, "Up remains shell history before entering suggestions")
    show()
    check(model.handle(key(125, "\u{f701}")) && model.navigating && model.selected == 0 && bytes.isEmpty, "First Down enters suggestions at the first row without changing shell input")
    check(model.handle(key(125, "\u{f701}")) && model.selected == 1 && bytes.isEmpty, "Further Down selects the next suggestion")
    check(model.handle(key(126, "\u{f700}")) && model.selected == 0 && bytes.isEmpty, "Up selects the previous suggestion inside the list")
    _ = model.handle(key(125, "\u{f701}"))
    check(model.handle(key(36, "\r")) && bytes == Array("hd ".utf8) && model.rows.isEmpty, "Enter inserts the selected suffix and closes suggestions without executing it")
    check(!model.handle(key(36, "\r")), "The next Enter is passed to the shell for execution")
    show()
    check(!model.handle(key(48, "\t")) && bytes.isEmpty && model.rows.isEmpty, "Tab dismisses client suggestions and remains native shell completion")
    show(); _ = model.handle(key(125, "\u{f701}"))
    check(model.handle(key(53, "\u{1b}")) && !model.handle(key(125, "\u{f701}")) && bytes.isEmpty, "Escape closes suggestions and restores shell arrows")
    show()
    check(model.accept(1) && bytes == Array("hd ".utf8) && model.rows.isEmpty && window.firstResponder === terminal, "A single mouse choice inserts that row and preserves terminal focus")
    show()
    terminal.feed(text: "x")
    _ = model.handle(key(125, "\u{f701}"))
    check(!model.accept(0) && bytes.isEmpty, "A stale mouse choice cannot modify a changed shell draft")
    terminal.feed(text: "\u{8} \u{8}")
    show(); _ = model.handle(key(125, "\u{f701}")); terminal.feed(text: "x")
    check(model.handle(key(36, "\r")) && bytes.isEmpty, "Enter on a stale active suggestion never executes the typed command")
    terminal.feed(text: "\u{1b}[?1049h")
    show()
    check(!model.handle(key(125, "\u{f701}")) && !model.accept(0) && bytes.isEmpty, "Full-screen terminal applications retain navigation and cannot receive suggestion text")
    terminal.feed(text: "\u{1b}[?1049l")
    checkCompletionMouse(check: check)
    let suite = "TermichCompletion." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let store = Store(historyLocation: directory.appendingPathComponent("completion.json"), startInitial: false, preferences: preferences)
    check(store.completionMode == "shell", "Native shell completion remains the default")
    store.completionMode = "termich"
    check(preferences.string(forKey: "completionMode") == "termich", "Completion choice persists")
    do {
        let db = HistoryDatabase(url: directory.appendingPathComponent("completion.sqlite"), keyProvider: { Data(repeating: 1, count: 32) })
        try db.open(); try db.record("ssh alpha", target: "ssh:one"); try db.record("ssh beta", target: "ssh:two")
        check(try db.suggestions("ssh ", target: "ssh:one").map(\.command) == ["ssh alpha"], "Indexed completion history is scoped to the connection")
    } catch { check(false, "Completion history: \(error)") }
}

func checkCompletionMouse(check: (Bool, String) -> Void) {
    let session = Session(Connection(kind: "shell", target: "/bin/sh"), theme: ThemeCatalog.all[0])
    session.started = true // Synthetic terminal only; no shell is launched.
    let terminal = session.terminal
    let model = terminal.completion
    model.enabled = { true }
    var bytes: [UInt8] = []
    terminal.inputSink = { bytes += $0 }
    let host = NSHostingView(rootView: TerminalHost(session: session, initiallyFocused: true)
        .overlay { CompletionPopup(model: model) }.frame(width: 800, height: 400))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
    defer { window.contentView = nil; window.close() }
    func pump(_ duration: Double) {
        let deadline = Date().addingTimeInterval(duration)
        while Date() < deadline {
            if let event = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.001), inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
            RunLoop.current.run(until: Date().addingTimeInterval(0.002))
        }
    }
    host.layoutSubtreeIfNeeded(); pump(0.1); window.makeFirstResponder(terminal)
    terminal.feed(text: "me@host ~ % ss")
    model.present([.init(value: "ssh ", detail: "SSH"), .init(value: "sshd ", detail: "SSH daemon")], for: "ss")
    NSApp.activate(ignoringOtherApps: true)
    pump(0.1)
    host.layoutSubtreeIfNeeded(); window.makeFirstResponder(terminal)
    guard let rect = CompletionLayout.frame(in: terminal.bounds.size, line: model.cursorLine, count: 2) else { check(false, "Mouse completion popup has a visible frame"); return }
    let localPoint = NSPoint(x: rect.minX + 70, y: terminal.bounds.height - (rect.minY + 10 + 45))
    let point = terminal.convert(localPoint, to: nil)
    for type: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)!
        NSApp.postEvent(event, atStart: false)
    }
    pump(0.2)
    if bytes != Array("hd ".utf8) || !model.rows.isEmpty || window.firstResponder !== terminal {
        print("COMPLETION_MOUSE bytes=\(bytes) rows=\(model.rows.count) focused=\(window.firstResponder === terminal) key=\(window.isKeyWindow)")
    }
    check(bytes == Array("hd ".utf8) && model.rows.isEmpty && window.firstResponder === terminal,
          "Actual popup mouse click inserts the clicked row once, without execution or losing terminal focus")
}
