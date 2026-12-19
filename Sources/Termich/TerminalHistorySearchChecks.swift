import AppKit
import SwiftUI
import SQLCipher
@_spi(TermichInput) import SwiftTerm

func checkTerminalHistorySearch(in directory: URL, check: (Bool, String) -> Void) {
    let suite = "TermichHistoryBridge." + UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    let history = CommandHistory(url: directory.appendingPathComponent("history-ui.sqlite"), preferences: prefs, keyProvider: { Data(repeating: 0x42, count: 32) })
    let connection = Connection(kind: "ssh", target: "fixture-server")
    history.record("echo app-only", connection: connection)
    history.record("echo foreign", connection: Connection(kind: "ssh", target: "other"))
    _ = history.search("", connection: nil, limit: 20)
    let home = directory.appendingPathComponent("csh-home")
    try! FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    try! ("set history=2000\nset prompt='# '\n" + ShellHistoryBridge.setup + "\n").write(to: home.appendingPathComponent(".cshrc"), atomically: true, encoding: .utf8)
    let pipeline = #"cat ./x.txt | awk '{print "./newfpm "$1}' | sort -u > ./x4.sh"#
    let noise = #"cd "`printf '%b' '\0057data\0057fixture'`""#
    let imported = home.appendingPathComponent("history-fixture")
    try! ("echo native-only\n" + pipeline + "\n" + noise + "\n").write(to: imported, atomically: true, encoding: .utf8)
    let session = Session(connection); session.started = true
    let terminal = session.terminal, model = terminal.historySearch
    model.history = history; model.target = connection.id; model.enabled = { true }
    terminal.completion.history = history; terminal.completion.target = connection.id
    terminal.completion.enabled = { true }; terminal.completion.isLocal = { false }
    model.requestShellHistory = { [weak session] in session?.requestShellHistory() ?? false }
    let host = NSHostingView(rootView: TerminalHost(session: session, initiallyFocused: true).overlay { TerminalHistorySearchPopup(model: model) }.frame(width: 1000, height: 550))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 550), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = host
    defer { model.dismiss(); terminal.terminateProcess(); window.contentView = nil; window.close() }
    NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil)
    func pump() {
        let end = Date().addingTimeInterval(0.04)
        while Date() < end {
            if let event = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.001), inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
            RunLoop.current.run(until: Date().addingTimeInterval(0.002))
        }
        host.layoutSubtreeIfNeeded()
    }
    func until(_ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(4)
        while !condition() && Date() < end { pump() }
        return condition()
    }
    func field(in view: NSView) -> ConnectionPickerSearchField? {
        if let result = view as? ConnectionPickerSearchField { return result }
        return view.subviews.lazy.compactMap { field(in: $0) }.first
    }
    func key(_ code: UInt16 = 15, text: String = "\u{12}", flags: NSEvent.ModifierFlags = .control) {
        NSApp.postEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: flags == .control ? "r" : text, isARepeat: false, keyCode: code)!, atStart: false)
        pump()
    }
    var env = ProcessInfo.processInfo.environment
    env["HOME"] = home.path; env["TERM"] = "xterm-256color"
    terminal.startProcess(executable: "/bin/tcsh", args: ["-i"], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: home.path)
    let ready = until { terminal.getTerminal().inputLineAtCursor() == "# " && terminal.shellHistoryBridge.source != nil }
    terminal.send(txt: "source -h '" + imported.path + "'\r")
    _ = until { terminal.getTerminal().inputLineAtCursor() == "# " }
    pump(); window.makeFirstResponder(terminal)
    key()
    check(ready && until { model.rows.contains { $0.command == pipeline } && !model.loading }, "First real Control-R opens a list combining this connection and live csh history over the existing PTY")
    check(!model.allConnections && model.rows.contains { $0.command == "echo app-only" } && !model.rows.contains { $0.command == "echo foreign" || $0.command == noise }, "Current list excludes other hosts and MC-generated path changes")
    check(!FileManager.default.fileExists(atPath: home.appendingPathComponent("x4.sh").path), "Importing native history never executes its pipeline or redirection")
    check(!session.text.contains("termich-history;") && !session.text.contains("0000000"), "History transfer does not dump its protocol or payload into visible terminal output")
    let focused = until { field(in: host)?.currentEditor() === window.firstResponder && field(in: host)?.currentEditor() != nil }
    check(focused, "The actual popup focuses its native search editor")
    key()
    check(until { model.allConnections && !model.loading && model.rows.contains { $0.command == "echo foreign" } && !model.rows.contains { $0.command == pipeline } }, "Second real Control-R from the text field shows only all Termich records, without persisting imported shell entries")
    key()
    check(until { !model.allConnections && !model.loading } && model.rows.contains { $0.command == pipeline }, "Third real Control-R from the text field returns to this shell's complete command list")
    if let editor = field(in: host)?.currentEditor() as? NSTextView { editor.insertText("cat ./x.txt", replacementRange: NSRange(location: 0, length: editor.string.utf16.count)) }
    check(until { !model.loading && model.rows.count == 1 && model.rows[0].command == pipeline }, "Searching finds the full native pipeline including awk, pipes and redirection")
    key(36, text: "\r", flags: [])
    check(until { !model.shown && terminal.getTerminal().inputLineAtCursor() == "# " + pipeline }, "Enter inserts the exact native command into csh without executing it")
    check(!FileManager.default.fileExists(atPath: home.appendingPathComponent("x4.sh").path), "Selecting a command does not create its redirected output")
    terminal.send(txt: "\u{15}")
    _ = until { terminal.getTerminal().inputLineAtCursor() == "# " }
    window.makeFirstResponder(terminal)
    for (code, text) in [(UInt16(8), "c"), (UInt16(0), "a"), (UInt16(17), "t")] { key(code, text: text, flags: []) }
    _ = until { terminal.getTerminal().inputLineAtCursor() == "# cat" }
    check(until { terminal.completion.rows.contains { $0.value == pipeline } }, "Typing at a bare remote prompt opens completion with the full live shell pipeline")
    key(); _ = until { model.shown && !model.loading }; key(53, text: "\u{1b}", flags: [])
    check(!model.shown && terminal.getTerminal().inputLineAtCursor() == "# cat", "Escape preserves the user's draft")
}

func checkMCNoise(in directory: URL, check: (Bool, String) -> Void) {
    let noise = #"cd "`printf '%b' '\0057data\0057fixture'`""#
    let setup = #"set echo_style=both ; set prompt='%n@%m:%~%# ' ; alias precmd 'echo -n;echo $cwd:q >>/tmp/mc-root/mc.pipe.123; kill -STOP $$'"#
    check(!CommandHistory.isUserCommand(noise) && !CommandHistory.isUserCommand(setup), "MC encoded navigation and pipe setup are recognized as internal")
    check(CommandHistory.isUserCommand("cd /data/fixture") && CommandHistory.isUserCommand(#"cat ./x.txt | awk '{print "./newfpm "$1}' | sort -u > ./x4.sh"#), "Ordinary cd and full user pipelines remain valid commands")
    let url = directory.appendingPathComponent("legacy-noise.sqlite")
    var db: OpaquePointer?
    sqlite3_open(url.path, &db)
    sqlite3_exec(db, "CREATE TABLE commands(id INTEGER PRIMARY KEY,target TEXT,command TEXT,time REAL);", nil,nil,nil)
    var statement: OpaquePointer?
    sqlite3_prepare_v2(db,"INSERT INTO commands(target,command,time) VALUES('ssh:fixture',?,0)",-1,&statement,nil)
    for value in ["cd /data/real",noise,setup,"echo real"] {
        sqlite3_reset(statement); value.withCString { _ = sqlite3_bind_text(statement,1,$0,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self)) }; sqlite3_step(statement)
    }
    sqlite3_finalize(statement); sqlite3_close(db)
    do {
        let backend = HistoryDatabase(url:url,keyProvider:{Data(repeating:0x42,count:32)});try backend.open()
        let rows = try backend.page("",target:"ssh:fixture",before:nil,limit:200)
        check(rows.map(\.command)==["echo real","cd /data/real"], "Already stored MC noise is filtered before result limits without deleting user records")
        check(try backend.suggestions("cd",target:"ssh:fixture").map(\.command)==["cd /data/real"], "Existing MC noise is also excluded from prefix suggestions")
    } catch { check(false,"Legacy noise filtering: \(error)") }
}

func runTerminalHistorySearchChecks() -> Never {
    _ = NSApplication.shared
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("termich-history-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var failures=0
    func check(_ ok:Bool,_ label:String){print("\(ok ? "PASS":"FAIL") \(label)");if !ok{failures+=1}}
    checkForegroundSSH(in:dir,check:check);checkMCNoise(in:dir,check:check);checkTerminalHistorySearch(in:dir,check:check)
    try? FileManager.default.removeItem(at:dir)
    exit(failures == 0 ? 0:1)
}
