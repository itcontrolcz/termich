import AppKit

func checkMCNavigation(in root: URL, check: (Bool, String) -> Void) {
    let executable = "/opt/homebrew/bin/mc"
    guard FileManager.default.isExecutableFile(atPath: executable) else { check(false, "MC navigation fixture is available"); return }
    let file = root.appendingPathComponent("navigation.txt")
    let contents = (1...400).map { String(format: "NAV_%04d ", $0) + String(repeating: "abcdef ", count: 8) }.joined(separator: "\n")
    do { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true); try contents.write(to: file, atomically: true, encoding: .utf8) }
    catch { check(false, "MC navigation fixture: \(error)"); return }
    for editor in [false, true] {
        let home = root.appendingPathComponent(editor ? "editor-home" : "viewer-home")
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        var env = ProcessInfo.processInfo.environment
        env["HOME"] = home.path; env["TERM"] = "xterm-256color"; env["LC_ALL"] = "en_US.UTF-8"
        env["XDG_CONFIG_HOME"] = home.appendingPathComponent("config").path
        env["XDG_CACHE_HOME"] = home.appendingPathComponent("cache").path
        env["XDG_DATA_HOME"] = home.appendingPathComponent("data").path
        env.removeValue(forKey: "COLUMNS"); env.removeValue(forKey: "LINES")
        let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 1100, height: 650))
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = view; window.makeKeyAndOrderFront(nil); window.makeFirstResponder(view)
        defer { view.terminateProcess(); window.contentView = nil; window.close() }
        view.startProcess(executable: executable, args: ["--nosubshell", editor ? "-e" : "-v", file.path], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: home.path)
        func pump(_ duration: Double) { RunLoop.current.run(until: Date().addingTimeInterval(duration)) }
        func screen() -> String { let t = view.getTerminal(); return (0..<t.rows).map { t.getLine(row: $0)?.translateToString(trimRight: true) ?? "" }.joined(separator: "\n") }
        func key(_ home: Bool, control: Bool = false, fn: Bool = false) {
            let char = home ? "\u{f729}" : "\u{f72b}"
            var flags: NSEvent.ModifierFlags = fn ? .function : []
            if control { flags.insert(.control) }
            view.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: char, charactersIgnoringModifiers: char, isARepeat: false, keyCode: fn ? (home ? 123 : 124) : (home ? 115 : 119))!)
            pump(0.15)
        }
        pump(0.7)
        check(screen().contains("NAV_0001"), "Actual MC \(editor ? "editor" : "viewer") opens navigation fixture")
        if editor {
            key(false)
            let end = view.getTerminal().getCursorLocation().x
            key(true, fn: true)
            let homeColumn = view.getTerminal().getCursorLocation().x
            check(end > 30 && homeColumn < 4, "Actual MC editor: End and Fn-Home move to line boundaries")
            key(false, control: true, fn: true)
            check(screen().contains("NAV_0400") && !screen().contains("NAV_0001"), "Actual MC editor: Control-Fn-End reaches the end of the file")
            key(true, control: true)
            check(screen().contains("NAV_0001") && !screen().contains("NAV_0400"), "Actual MC editor: Control-Home returns to the start of the file")
        } else {
            key(false, fn: true)
            check(screen().contains("NAV_0400") && !screen().contains("NAV_0001"), "Actual MC viewer: Fn-End reaches the end of the file")
            key(true)
            check(screen().contains("NAV_0001") && !screen().contains("NAV_0400"), "Actual MC viewer: Home returns to the start of the file")
        }
    }
    check((try? String(contentsOf: file)) == contents, "MC navigation leaves the file unchanged")
}
