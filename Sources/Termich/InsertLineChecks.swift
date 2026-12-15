import AppKit

func checkInsertLines(check: (Bool, String) -> Void) {
    for alternate in [false, true] {
        let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
        if alternate { view.feed(text: "\u{1b}[?1049h") }
        view.feed(text: "\u{1b}[2J")
        for (i, label) in ["A", "B", "C", "D", "E", "F"].enumerated() {
            view.feed(text: "\u{1b}[\(i + 1);1H\(label)")
        }
        view.feed(text: "\u{1b}[2;5r\u{1b}[3;1H\u{1b}[L")
        let t = view.getTerminal()
        func row(_ n: Int) -> String { t.getLine(row: n)?.translateToString(trimRight: true) ?? "" }
        check((0..<6).map(row) == ["A", "B", "", "C", "D", "F"], "Insert line respects cursor and scrolling region (alternate: \(alternate))")
        view.feed(text: "\u{1b}[999999L")
        check((0..<6).map(row) == ["A", "B", "", "", "", "F"], "Oversized insert count is bounded to remaining screen rows (alternate: \(alternate))")
    }
}

func runInsertLineChecks() -> Never {
    _ = NSApplication.shared
    var failures = 0
    checkInsertLines { ok, label in print("\(ok ? "PASS" : "FAIL") \(label)"); if !ok { failures += 1 } }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("termich-f4-" + UUID().uuidString)
    checkMCF4(in: root) { ok, label in print("\(ok ? "PASS" : "FAIL") \(label)"); if !ok { failures += 1 } }
    try? FileManager.default.removeItem(at: root)
    exit(failures == 0 ? 0 : 1)
}

func checkMCF4(in root: URL, check: (Bool, String) -> Void) {
    for normalScreen in [false, true] {
        let dir = root.appendingPathComponent(normalScreen ? "normal" : "alternate")
        let files = dir.appendingPathComponent("files")
        let home = dir.appendingPathComponent("home")
        try! FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        try! FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let file = files.appendingPathComponent("f4.txt")
        let original = "MC_F4_EDITOR_CONTENT\nsecond line\n"
        try! original.write(to: file, atomically: true, encoding: .utf8)
        let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 900, height: 500))
        var env = ProcessInfo.processInfo.environment
        env["HOME"] = home.path; env["TERM"] = "xterm-256color"; env["LC_ALL"] = "en_US.UTF-8"; env["SHELL"] = "/bin/sh"
        env["XDG_CONFIG_HOME"] = home.appendingPathComponent("config").path
        env["XDG_CACHE_HOME"] = home.appendingPathComponent("cache").path
        env["XDG_DATA_HOME"] = home.appendingPathComponent("data").path
        env.removeValue(forKey: "COLUMNS"); env.removeValue(forKey: "LINES")
        view.startProcess(executable: "/opt/homebrew/bin/mc", args: ["--nosubshell"] + (normalScreen ? ["-X"] : []) + [files.path, files.path], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: files.path)
        defer { view.terminateProcess() }
        func screen() -> String { let t = view.getTerminal(); return (0..<t.rows).map { t.getLine(row: $0)?.translateToString(trimRight: true) ?? "" }.joined(separator: "\n") }
        func wait(_ condition: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(3)
            while !condition() && Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
            return condition()
        }
        guard wait({ screen().contains("f4.txt") }) else { check(false, "MC F4 fixture opens file panel"); continue }
        view.send(txt: "\u{1b}[F")
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "\u{f707}", charactersIgnoringModifiers: "\u{f707}", isARepeat: false, keyCode: 118)!
        view.keyDown(with: event)
        let opened = wait { screen().contains("MC_F4_EDITOR_CONTENT") }
        check(opened, "Actual MC F4 opens editor without crashing (normal screen: \(normalScreen))")
        if !opened { print(screen()) }
        check((try? String(contentsOf: file)) == original, "MC F4 test leaves the file unchanged")
    }
}
