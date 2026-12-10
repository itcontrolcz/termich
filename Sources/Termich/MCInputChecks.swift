import AppKit
import SwiftTerm

func checkFunctionKeys(check: (Bool, String) -> Void) {
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 900, height: 500))
    let codes: [UInt16] = [122,120,99,118,96,97,98,100,101,109,103,111]
    var bytes: [UInt8] = []
    view.inputSink = { bytes += $0 }
    for flags: NSEvent.ModifierFlags in [[], .function] {
        var all = true
        for index in 0..<12 {
            bytes = []
            let char = String(UnicodeScalar(0xF704 + index)!)
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: char, charactersIgnoringModifiers: char, isARepeat: false, keyCode: codes[index])!
            view.keyDown(with: event)
            if bytes != EscapeSequences.cmdF[index] { print("FKEY index=\(index + 1) flags=\(flags.rawValue) bytes=\(bytes)"); all = false }
        }
        check(all, "F1–F12 reach the PTY with function modifier \(flags.contains(.function))")
    }
    var modified = true
    for (index, flags, expected) in [(0, NSEvent.ModifierFlags.shift, "\u{1b}[1;2P"), (4, .control, "\u{1b}[15;5~"), (2, .option, "\u{1b}[1;3R")] {
        bytes = []
        let char = String(UnicodeScalar(0xF704 + index)!)
        view.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: char, charactersIgnoringModifiers: char, isARepeat: false, keyCode: codes[index])!)
        modified = modified && bytes == Array(expected.utf8)
    }
    check(modified, "Modified function keys use xterm sequences instead of inserting private Unicode characters")
    for application in [false, true] {
        view.feed(text: application ? "\u{1b}[?1h" : "\u{1b}[?1l")
        var arrows = true
        for (index, code) in [UInt16(126),125,123,124].enumerated() {
            bytes = []
            let char = String(UnicodeScalar(0xF700 + index)!)
            view.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: char, charactersIgnoringModifiers: char, isARepeat: false, keyCode: code)!)
            arrows = arrows && bytes == Array(((application ? "\u{1b}O" : "\u{1b}[") + ["A","B","D","C"][index]).utf8)
        }
        check(arrows, "Arrow keys reach MC/dialogs with application cursor mode \(application)")
    }

}

func checkMCInput(in directory: URL, check: (Bool, String) -> Void) {
    let executable = "/opt/homebrew/bin/mc"
    guard FileManager.default.isExecutableFile(atPath: executable) else { check(false, "Local MC is available for input integration checks"); return }
    do {
        let files = directory.appendingPathComponent("files"), home = directory.appendingPathComponent("home")
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: home.appendingPathComponent("config/mc"), withIntermediateDirectories: true)
        try "[Panels]\nmouse_move_pages=false\n".write(to: home.appendingPathComponent("config/mc/ini"), atomically: true, encoding: .utf8)
        for index in 0..<800 { try String(format: "MC_SELECTED_%04d\n", index).write(to: files.appendingPathComponent(String(format: "ROW_%04d", index)), atomically: true, encoding: .utf8) }
        let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 1000, height: 600))
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = view; window.makeKeyAndOrderFront(nil); window.makeFirstResponder(view)
        defer { view.terminateProcess(); window.contentView = nil; window.close() }
        var env = ProcessInfo.processInfo.environment
        env["HOME"] = home.path; env["TERM"] = "xterm-256color"; env["LC_ALL"] = "en_US.UTF-8"; env["SHELL"] = "/bin/sh"
        env["XDG_CONFIG_HOME"] = home.appendingPathComponent("config").path; env["XDG_CACHE_HOME"] = home.appendingPathComponent("cache").path; env["XDG_DATA_HOME"] = home.appendingPathComponent("data").path
        env.removeValue(forKey: "COLUMNS"); env.removeValue(forKey: "LINES")
        view.startProcess(executable: executable, args: ["--nosubshell", files.path, files.path], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: files.path)
        func screen() -> String { let t = view.getTerminal(); return (0..<t.rows).map { t.getLine(row: $0)?.translateToString(trimRight: true) ?? "" }.joined(separator: "\n") }
        func pump(_ duration: Double) {
            let deadline = Date().addingTimeInterval(duration)
            while Date() < deadline {
                if let event = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.001), inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
                RunLoop.current.run(until: Date().addingTimeInterval(0.002))
            }
        }
        func wait(_ condition: () -> Bool, timeout: Double = 2) -> Bool {
            let deadline = Date().addingTimeInterval(timeout)
            while !condition() && Date() < deadline { pump(0.01) }
            return condition()
        }
        guard wait({ screen().contains("ROW_0000") }) else { check(false, "MC opens the isolated file panel"); print(screen()); return }
        func fkey(_ index: Int, flags: NSEvent.ModifierFlags = []) {
            let codes: [UInt16] = [122,120,99,118,96,97,98,100,101,109,103,111]
            let char = String(UnicodeScalar(0xF704 + index - 1)!)
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: char, charactersIgnoringModifiers: char, isARepeat: false, keyCode: codes[index-1])!
            NSApp.postEvent(event, atStart: false); pump(0.15)
        }
        fkey(9)
        let down = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\u{f701}", charactersIgnoringModifiers: "\u{f701}", isARepeat: false, keyCode: 125)!
        view.keyDown(with: down); pump(0.15)
        let menu = screen().contains("Listing format") || screen().contains("Listing mode")
        check(menu, "Actual AppKit F9 and Down open the MC menu without requiring Fn flags")
        if !menu { print("MC_MENU_DEBUG\n" + screen()) }
        if !menu { view.send(txt: "\u{1b}[20~"); pump(0.1) }
        view.send(txt: "\u{1b}"); pump(1.1)
        view.getTerminal().sendEvent(buttonFlags: 0, x: 10, y: 4)
        view.getTerminal().sendEvent(buttonFlags: 3, x: 10, y: 4)
        pump(0.15)
        func selection() -> Int? {
            fkey(3)
            let opened = wait({ screen().contains("MC_SELECTED_") })
            let snapshot = screen()
            let result = snapshot.range(of: "MC_SELECTED_[0-9]{4}", options: .regularExpression).flatMap { Int(snapshot[$0].suffix(4)) }
            if opened { fkey(10, flags: .function); _ = wait({ !screen().contains("MC_SELECTED_") && screen().contains("ROW_") }) }
            if !opened { print("MC VIEWER DEBUG\n" + snapshot) }
            return result
        }
        let before = selection()
        view.wheelScrolling.receive(delta: -160, precise: true, phase: .began, application: true, lineHeight: 16, rows: view.getTerminal().rows, x: 0.25, y: 0.4)
        view.wheelScrolling.receive(delta: 0, precise: true, phase: .ended, application: true, lineHeight: 16, rows: view.getTerminal().rows, x: 0.25, y: 0.4)
        pump(0.2)
        let afterBatch = selection()
        for index in 0..<48 {
            view.wheelScrolling.receive(delta: -6, precise: true, phase: index == 0 ? .began : .changed, application: true, lineHeight: 16, rows: view.getTerminal().rows, x: 0.25, y: 0.4)
            pump(1.0 / 120)
        }
        view.wheelScrolling.receive(delta: 0, precise: true, phase: .ended, application: true, lineHeight: 16, rows: view.getTerminal().rows, x: 0.25, y: 0.4)
        pump(0.2)
        let afterGesture = selection()
        print("MC_SCROLL before=\(String(describing: before)) batch=\(String(describing: afterBatch)) gesture=\(String(describing: afterGesture)) mouse=\(view.getTerminal().mouseMode)")
        check(before != nil && afterBatch != nil && afterBatch! - before! >= 8, "Actual MC consumes a multi-step wheel batch rather than a single row")
        check(afterBatch != nil && afterGesture != nil && afterGesture! - afterBatch! >= 40, "Actual MC follows a stream of small trackpad deltas across many rows")
        view.wheelScrolling.receive(delta: -160, precise: true, momentum: .began, application: true, lineHeight: 16, rows: view.getTerminal().rows, x: 0.25, y: 0.4)
        view.wheelScrolling.receive(delta: -160, precise: true, momentum: .changed, application: true, lineHeight: 16, rows: view.getTerminal().rows, x: 0.25, y: 0.4)
        pump(0.2)
        check(selection() == afterGesture, "Actual MC stops after release and ignores trackpad momentum")
    } catch { check(false, "MC input integration: \(error)") }
}

func runMCInputChecks() -> Never {
    _ = NSApplication.shared
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("termich-mc-input-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var failures = 0
    func check(_ condition: Bool, _ label: String) { print("\(condition ? "PASS" : "FAIL") \(label)"); if !condition { failures += 1 } }
    checkCopyAfterResize(check: check)
    checkFunctionKeys(check: check); checkMCInput(in: directory, check: check)
    checkMCNavigation(in: directory.appendingPathComponent("navigation"), check: check)
    try? FileManager.default.removeItem(at: directory)
    exit(failures == 0 ? 0 : 1)
}
