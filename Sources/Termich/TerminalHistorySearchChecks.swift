import AppKit
@_spi(TermichInput) import SwiftTerm

func checkTerminalHistorySearch(in directory: URL, check: (Bool, String) -> Void) {
    let suite = "TermichReverseSearch." + UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    let history = CommandHistory(url: directory.appendingPathComponent("reverse-search.sqlite"), preferences: prefs, keyProvider: { Data(repeating: 0x42, count: 32) })
    let connection = Connection(kind: "ssh", target: "needle-host")
    history.record("echo alpha", connection: connection)
    history.record("tail log", connection: connection)
    history.record("echo alpha", connection: connection)
    history.record("echo foreign", connection: Connection(kind: "ssh", target: "other"))
    _ = history.search("", connection: connection, limit: 20)
    let terminal = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 900, height: 400))
    let window = NSWindow(contentRect: terminal.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = terminal; window.makeKeyAndOrderFront(nil); window.makeFirstResponder(terminal)
    defer { window.contentView = nil; window.close() }
    let model = terminal.historySearch
    model.history = history; model.target = connection.id; model.enabled = { true }
    var bytes: [UInt8] = []
    terminal.inputSink = { bytes += $0 }
    func key(_ code: UInt16 = 15, _ text: String = "r", _ flags: NSEvent.ModifierFlags = .control) {
        terminal.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!)
    }
    func wait() {
        let end = Date().addingTimeInterval(3)
        while model.loading && Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
    }
    for prompt in ["hyperion# ", "hyperion% ", "$ ", "# ", "root@hyperion:~ # "] {
        terminal.feed(text: "\u{1b}c" + prompt)
        bytes = []; _ = model.begin(); wait()
        check(model.shown && bytes.isEmpty, "Control-R recognizes a remote shell prompt without starting MC: " + prompt)
        model.dismiss()
    }
    terminal.feed(text: "\u{1b}c")
    terminal.feed(text: "me@host ~ % ")
    _ = model.begin(); wait()
    check(model.shown && bytes.isEmpty && model.rows.map(\.command) == ["echo alpha", "tail log"], "Termich search opens current-connection history, deduplicated and newest first, without sending to SSH")
    model.allConnections = true; wait()
    check(model.rows.contains { $0.command == "echo foreign" && $0.target == "ssh:other" }, "Global history scope includes commands from other connections with their origins")
    model.query = "foreign"; wait()
    check(model.rows.count == 1 && model.rows.first?.target == "ssh:other", "Global history scope searches command text across Termich")
    model.dismiss(); _ = model.begin(); wait()
    check(!model.allConnections && model.rows.map(\.command) == ["echo alpha", "tail log"], "Each Control-R starts with the current connection even after a global search")
    check(TerminalHistorySearch.originLabel("ssh:other") == "other", "Global history shows a readable source host")
    model.query = "pha"; wait()
    check(model.rows.map(\.command) == ["echo alpha"], "History picker searches inside commands rather than just completing a prefix")
    model.query = "needle-host"; wait()
    check(model.rows.isEmpty, "History picker searches command text, not the connection name")
    model.query = ""; wait(); model.move(1)
    check(model.selected == 1 && model.accept() && bytes == Array("tail log".utf8) && !model.shown, "Arrows select a command and Enter inserts without sending a newline")
    bytes = []; _ = model.begin(); wait()
    model.query = "search text must stay local"
    let field = ConnectionPickerSearchField()
    field.onReverseSearch = { model.useShellHistory() }
    let reverse = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .control, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\u{12}", charactersIgnoringModifiers: "r", isARepeat: false, keyCode: 15)!
    check(field.handleReverseSearch(reverse) && !model.shown && bytes == [18] && window.firstResponder === terminal, "Control-R from the popup returns focus and sends exactly native reverse search, without sending the popup query")
    bytes = []; terminal.feed(text: "draft")
    _ = model.begin(); wait(); model.dismiss()
    check(bytes.isEmpty && terminal.getTerminal().inputLineAtCursor()?.hasSuffix("draft") == true, "Escape preserves the original shell draft without sending erase or input bytes")
    _ = model.begin(); model.query = "alpha"; wait()
    check(model.accept() && bytes == [21] + Array("echo alpha".utf8), "Accepting a history command replaces the previous draft without executing")
    bytes = []; _ = model.begin(); model.query = "alpha"; wait(); terminal.feed(text: "changed")
    check(!model.accept() && bytes.isEmpty, "History insertion refuses to replace input changed while search was open")
    model.dismiss(); model.enabled = { false }; key()
    check(bytes == [18] && !model.shown, "Native-shell preference passes Control-R through unchanged")
    bytes = []; model.enabled = { true }; terminal.feed(text: "\u{1b}[?1049h"); key()
    check(bytes == [18] && !model.shown, "Full-screen applications retain their own Control-R shortcut")
    terminal.feed(text: "\u{1b}[?1049l\r\nPassword: "); bytes = []; key()
    check(!model.shown && bytes == [18], "Password prompts are never replaced with history search")
    terminal.feed(text: "\u{1b}c")
    terminal.inputSink = nil
    var env = ProcessInfo.processInfo.environment
    env["HOME"] = directory.path; env["TERM"] = "xterm-256color"; env["PS1"] = "me@host ~ % "
    env.removeValue(forKey: "ENV"); env.removeValue(forKey: "BASH_ENV")
    terminal.startProcess(executable: "/bin/bash", args: ["--noprofile", "--norc", "-i"], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: directory.path)
    defer { terminal.terminateProcess() }
    func until(_ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(3)
        while !condition() && Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
        return condition()
    }
    let ready = until { terminal.getTerminal().inputLineAtCursor()?.hasSuffix("% ") == true }
    terminal.send(txt: "echo unfinished")
    let echoed = until { terminal.getTerminal().inputLineAtCursor()?.hasSuffix("echo unfinished") == true }
    key()
    check(!model.shown && model.shellSearchActive, "First Control-R delegates to the actual shell")
    check(until { (0..<terminal.getTerminal().rows).contains { terminal.getTerminal().getLine(row: $0)?.translateToString(trimRight: true).contains("reverse-i-search") == true } }, "Native Readline history search is visibly active")
    key(); wait()
    let restored = until { model.readyForInsertion }
    check(model.shown && restored, "Second Control-R aborts native search and waits for the restored draft before opening Termich history")
    model.query = ""; wait()
    check(model.allConnections && model.rows.contains { $0.command == "echo foreign" }, "Second Control-R opens recorded Termich history across connections")
    check(model.useShellHistory() && !model.shown && model.shellSearchActive, "Third Control-R returns from Termich to native shell history")
    _ = until { (0..<terminal.getTerminal().rows).contains { terminal.getTerminal().getLine(row: $0)?.translateToString(trimRight: true).contains("reverse-i-search") == true } }
    key(); wait()
    check(until { model.readyForInsertion } && model.shown, "Fourth Control-R returns to Termich history with the same draft")
    model.query = "alpha"; wait()
    let accepted = model.accept()
    let inserted = until { terminal.getTerminal().inputLineAtCursor()?.hasSuffix("echo alpha") == true }
    func outputContainsAlpha() -> Bool {
        let t = terminal.getTerminal()
        return (0..<t.rows).contains { t.getLine(row: $0)?.translateToString(trimRight: true) == "alpha" }
    }
    check(ready && echoed && accepted && inserted && !outputContainsAlpha(), "Actual PTY replaces the draft with a history command without running it")
    terminal.send(txt: "\r")
    check(until { outputContainsAlpha() }, "A subsequent Enter executes the inserted command in the same shell")
    checkTcshHistorySwitch(in: directory, history: history, target: connection.id, check: check)
    let store = Store(historyLocation: directory.appendingPathComponent("reverse-connections.json"), startInitial: false, preferences: prefs, commandHistory: history)
    check(store.historySearchMode == "termich", "Control-R history search is enabled by default independently of suggestions")
    store.historySearchMode = "shell"
    check(prefs.string(forKey: "historySearchMode") == "shell", "Native Control-R preference persists")
}

func runTerminalHistorySearchChecks() -> Never {
    _ = NSApplication.shared
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("termich-history-search-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var failures = 0
    checkTerminalHistorySearch(in: directory) { ok, label in print("\(ok ? "PASS" : "FAIL") \(label)"); if !ok { failures += 1 } }
    try? FileManager.default.removeItem(at: directory)
    exit(failures == 0 ? 0 : 1)
}

private func checkTcshHistorySwitch(in directory: URL, history: CommandHistory, target: String, check: (Bool, String) -> Void) {
    let t = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 900, height: 400))
    let window = NSWindow(contentRect: t.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = t; window.makeKeyAndOrderFront(nil); window.makeFirstResponder(t)
    defer { t.terminateProcess(); window.contentView = nil; window.close() }
    let model = t.historySearch
    model.history = history; model.target = target; model.enabled = { true }
    var env = ProcessInfo.processInfo.environment
    env["HOME"] = directory.path; env["TERM"] = "xterm-256color"; env["LC_ALL"] = "en_US.UTF-8"
    t.startProcess(executable: "/bin/tcsh", args: ["-f", "-i"], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: directory.path)
    func until(_ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(4)
        while !condition() && Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
        return condition()
    }
    RunLoop.current.run(until: Date().addingTimeInterval(0.15))
    t.send(txt: "set prompt = 'scimitar# '\r")
    let ready = until { t.getTerminal().inputLineAtCursor() == "scimitar# " }
    t.send(txt: "echo unfinished")
    let echoed = until { t.getTerminal().inputLineAtCursor()?.hasSuffix("echo unfinished") == true }
    func reverse() {
        t.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .control, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\u{12}", charactersIgnoringModifiers: "r", isARepeat: false, keyCode: 15)!)
    }
    reverse()
    RunLoop.current.run(until: Date().addingTimeInterval(0.15))
    check(ready && echoed && model.shellSearchActive && !model.shown, "Actual tcsh receives the first Control-R at a host-only remote-style prompt")
    reverse()
    let restored = until { model.shown && model.readyForInsertion && !model.loading }
    model.query = "alpha"
    _ = until { !model.loading }
    let accepted = model.accept()
    check(restored && accepted && until { t.getTerminal().inputLineAtCursor() == "scimitar# echo alpha" }, "Actual tcsh restores the original draft and accepts a Termich history command without execution")
}
