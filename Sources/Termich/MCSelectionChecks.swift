import AppKit

func checkMCSelectionScroll(in directory: URL, check: (Bool, String) -> Void) {
    let file = directory.appendingPathComponent("selection.log")
    let lines = (1...240).map { $0 % 7 == 0 ? "" : String(format: "COPY_%04d  příliš žluťoučký kůň", $0) }
    let contents = lines.joined(separator: "\n")
    do { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true); try contents.write(to: file, atomically: true, encoding: .utf8) }
    catch { check(false, "MC selection fixture: \(error)"); return }
    for editor in [false, true] {
        let home = directory.appendingPathComponent(editor ? "editor-home" : "viewer-home")
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        var env = ProcessInfo.processInfo.environment
        env["HOME"] = home.path; env["TERM"] = "xterm-256color"; env["LC_ALL"] = "en_US.UTF-8"
        env["XDG_CONFIG_HOME"] = home.appendingPathComponent("config").path
        env["XDG_CACHE_HOME"] = home.appendingPathComponent("cache").path
        env["XDG_DATA_HOME"] = home.appendingPathComponent("data").path
        env.removeValue(forKey: "COLUMNS"); env.removeValue(forKey: "LINES")
        let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 900, height: 420))
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = view; window.makeKeyAndOrderFront(nil)
        var held = 1
        view.selectionMouseButtons = { held }
        view.startProcess(executable: "/opt/homebrew/bin/mc", args: ["--nosubshell", editor ? "-e" : "-v", file.path], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: home.path)
        func pump(_ duration: Double) { RunLoop.current.run(until: Date().addingTimeInterval(duration)) }
        func screen() -> [String] { let t = view.getTerminal(); return (0..<t.rows).map { t.getLine(row: $0)?.translateToString(trimRight: true) ?? "" } }
        func marker(_ text: String) -> Int? {
            guard let match = text.range(of: "COPY_[0-9]{4}", options: .regularExpression) else { return nil }
            return Int(text[match].suffix(4))
        }
        func event(_ type: NSEvent.EventType, row: Int, col: Int) -> NSEvent {
            let h = view.getOptimalFrameSize().height / CGFloat(view.getTerminal().rows)
            let w = view.getOptimalFrameSize().width / CGFloat(view.getTerminal().cols)
            let p = view.convert(NSPoint(x: (CGFloat(col) + 0.1) * w, y: view.bounds.height - (CGFloat(row) + 0.5) * h), to: nil)
            return NSEvent.mouseEvent(with: type, location: p, modifierFlags: .function, timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        pump(0.5)
        let initial = screen(), rows = view.getTerminal().rows
        check(view.alternateSelectionNavigation() != nil && initial.contains(where: { $0.contains("COPY_0001") }), "Actual MC \(editor ? "editor" : "viewer") supports selection navigation")
        view.mouseDown(with: event(.leftMouseDown, row: 3, col: 0))
        view.mouseDragged(with: event(.leftMouseDragged, row: rows + 2, col: 0))
        pump(0.85)
        held = 0
        view.mouseUp(with: event(.leftMouseUp, row: rows + 2, col: 0))
        pump(0.15)
        let after = screen()
        let last = (1..<(rows - 1)).reversed().compactMap { row -> Int? in marker(after[row]).map { $0 + rows - 2 - row } }.first
        let copied = view.getSelection() ?? ""
        let expected = last.map { lines[2..<$0].joined(separator: "\n") } ?? ""
        check(last.map { $0 > rows - 2 } == true && copied == expected,
              "Actual MC \(editor ? "editor" : "viewer") scrolls during Fn-selection and copies all observed lines exactly once, including Unicode and blank lines")
        if copied != expected {
            print("MC SELECTION DEBUG editor=\(editor) footer=\(initial.last ?? "") last=\(last ?? -1)\nSCREEN:\n\(after.joined(separator: "\n"))\nCOPIED:\n\(copied)\nEXPECTED:\n\(expected)")
        }
        pump(0.2)
        check(screen() == after, "MC selection scrolling stops after mouse release")
        held = 1
        let beforeUp = screen()
        let previousFirst = beforeUp.dropFirst().compactMap(marker).first ?? 0
        view.mouseDown(with: event(.leftMouseDown, row: rows - 5, col: 10))
        view.mouseDragged(with: event(.leftMouseDragged, row: -2, col: 0))
        pump(0.4)
        held = 0 // MouseUp can be lost when releasing outside the window.
        pump(0.15)
        let upScreen = screen(), selectedUp = view.getSelection() ?? ""
        let nextFirst = upScreen.dropFirst().compactMap(marker).first ?? previousFirst
        check(nextFirst < previousFirst && selectedUp.contains(String(format: "COPY_%04d", nextFirst)) && !selectedUp.contains("10Quit"),
              "Actual MC selection scrolls upward across the original viewport without copying its toolbar")
        pump(0.2)
        check(screen() == upScreen, "Actual MC selection stops even when the mouse-up event is lost")
        view.terminateProcess(); window.contentView = nil; window.close(); pump(0.1)
    }
    check((try? String(contentsOf: file)) == contents, "MC selection scrolling never modifies the viewed file")
}

func runMCSelectionChecks() -> Never {
    _ = NSApplication.shared
    var failures = 0
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("TermichMCSelection-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    checkMCSelectionScroll(in: directory) { passed, label in print("\(passed ? "PASS" : "FAIL") \(label)"); if !passed { failures += 1 } }
    exit(failures == 0 ? 0 : 1)
}
