import AppKit

func checkCompletion(in directory: URL, check: (Bool, String) -> Void) {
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
    terminal.feed(text: "me@host ~ % s")
    model.inputWillChange(key(1, "s"))
    terminal.feed(text: "s")
    model.rows = [.init(value: "ssh ", detail: "SSH"), .init(value: "sshd ", detail: "SSH daemon")]
    check(model.handle(key(125, "\u{f701}")) && model.selected == 1 && bytes.isEmpty, "Down selects a suggestion without changing shell input")
    check(model.handle(key(126, "\u{f700}")) && model.selected == 0 && bytes.isEmpty, "Up selects the previous suggestion without terminal input")
    check(model.handle(key(48, "\t")) && bytes == Array("h ".utf8), "Tab inserts only the suggested suffix without submitting the command")
    terminal.feed(text: "h "); model.outputChanged(); bytes = []
    check(model.handle(key(48, "\t")) && bytes == [127,127] + Array("hd ".utf8), "Repeated Tab cycles only its own inserted text")
    terminal.feed(text: "\u{8} \u{8}\u{8} \u{8}hd "); model.outputChanged(); bytes = []
    check(model.handle(key(126, "\u{f700}")) && model.selected == 0 && bytes.isEmpty, "Arrow navigation remains available after Tab completion")
    check(model.handle(key(48, "\t")) && bytes == [127,127,127] + Array("h ".utf8), "Tab accepts the arrow-selected suggestion after a previous completion")
    terminal.feed(text: "\u{8} \u{8}\u{8} \u{8}\u{8} \u{8}h "); model.outputChanged(); bytes = []
    check(model.handle(key(53, "\u{1b}")) && !model.handle(key(48, "\t")), "Escape restores native shell Tab completion")
    check(!model.handle(key(125, "\u{f701}")), "Closed suggestions leave arrows to shell history")
    terminal.feed(text: "\u{1b}[?1049h")
    model.rows = [.init(value: "ssh ", detail: "SSH")]
    check(!model.handle(key(48, "\t")) && !model.handle(key(125, "\u{f701}")), "Full-screen terminal applications retain Tab and arrows")
    terminal.feed(text: "\u{1b}[?1049l")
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
