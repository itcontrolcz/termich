import AppKit
@_spi(TermichDiagnostics) import SwiftTerm

func checkOutputFlow(in directory: URL, check: (Bool, String) -> Void) {
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
    var environment = ProcessInfo.processInfo.environment
    environment["HOME"] = directory.path
    environment["TERM"] = "xterm-256color"
    environment["PS1"] = "FLOW_READY> "
    environment.removeValue(forKey: "ENV")
    environment.removeValue(forKey: "BASH_ENV")
    view.startProcess(executable: "/bin/sh", args: ["-i"], environment: environment.map { "\($0.key)=\($0.value)" }, currentDirectory: directory.path)
    defer { view.terminateProcess() }
    func visibleLines() -> [String] {
        let terminal = view.getTerminal()
        return (0..<terminal.rows).compactMap { terminal.getLine(row: $0)?.translateToString(trimRight: true) }
    }
    func wait(_ condition: () -> Bool, timeout: Double) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.005)) }
        return condition()
    }
    guard wait({ visibleLines().contains { $0.contains("FLOW_READY>") } }, timeout: 2) else {
        check(false, "Output flood fixture starts an interactive PTY shell")
        return
    }
    var beats = 0
    var lastBeat = ProcessInfo.processInfo.systemUptime
    var longestGap: Double = 0
    let heartbeat = Timer(timeInterval: 0.01, repeats: true) { _ in
        let now = ProcessInfo.processInfo.systemUptime
        longestGap = max(longestGap, now - lastBeat)
        lastBeat = now
        beats += 1
    }
    RunLoop.main.add(heartbeat, forMode: .common)
    defer { heartbeat.invalidate() }
    view.send(txt: "/usr/bin/yes TERMICH_CONTINUOUS_OUTPUT\r")
    let flooded = wait({ view.getTerminal().getTopVisibleRow() > 200 }, timeout: 3)
    // Keep the flood running long enough to sample the heartbeat. A fast
    // machine can otherwise finish this fixture before its first 10 ms tick.
    let sampleUntil = Date().addingTimeInterval(0.15)
    while Date() < sampleUntil { RunLoop.current.run(until: Date().addingTimeInterval(0.005)) }
    let interruptStart = ProcessInfo.processInfo.systemUptime
    let controlC = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .control, timestamp: 0, windowNumber: 0, context: nil, characters: "c", charactersIgnoringModifiers: "c", isARepeat: false, keyCode: 8)!
    view.keyDown(with: controlC)
    let interrupted = wait({ visibleLines().contains { $0.contains("FLOW_READY>") } }, timeout: 2)
    let latency = ProcessInfo.processInfo.systemUptime - interruptStart
    check(flooded && interrupted && latency < 1,
          "Actual Control-C interrupts continuous PTY output and returns to a live shell within one second")
    if longestGap >= 0.3 { print("Output heartbeat maximum gap: \(longestGap), interrupt latency: \(latency)") }
    check(beats > 0 && longestGap < 0.3,
          "Main-run-loop heartbeat remains responsive during continuous output")
    view.send(txt: "printf '__TERMICH_AFTER_INTERRUPT__\\n'\r")
    let resumed = wait({ visibleLines().contains("__TERMICH_AFTER_INTERRUPT__") }, timeout: 2)
    check(resumed, "The same PTY accepts and executes the next command after interrupting a flood")
    if !interrupted { view.send(txt: "\u{3}") }
}

func checkVisibleOutputInterrupt(in directory: URL, rawTransport: Bool = false, scrollBack: Bool = false, check: (Bool, String) -> Void) {
    let session = Session(Connection(kind: "shell", target: "/bin/sh"), theme: ThemeCatalog.find("homebrew-blue"))
    let view = session.terminal
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 650), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = view
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(view)
    defer { view.terminateProcess(); window.contentView = nil; window.close() }
    let line = #"www.example.test 192.0.2.42 - - [08/Dec/2026:16:01:47 +0100] "GET /catalog/search?query=alpha%20beta&filter=one-two-three%3D4 HTTP/1.1" 200 5000 "https://example.test/items?sort=price&n=2500" "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/152.0 Safari/537.36""#
    let file = directory.appendingPathComponent("interrupt-access.log")
    do { try ((1...40_000).map { line.replacingOccurrences(of: "example.test", with: "\($0).example.test") }.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8) }
    catch { check(false, "Large access-log interrupt fixture"); return }
    var environment = ProcessInfo.processInfo.environment
    environment["HOME"] = directory.path; environment["TERM"] = "xterm-256color"; environment["PS1"] = "VISIBLE_READY> "
    environment.removeValue(forKey: "ENV"); environment.removeValue(forKey: "BASH_ENV")
    view.startProcess(executable: rawTransport ? "/usr/bin/script" : "/bin/sh", args: rawTransport ? ["-q", "/dev/null", "/bin/sh", "-i"] : ["-i"], environment: environment.map { "\($0.key)=\($0.value)" }, currentDirectory: directory.path)
    func visible() -> [String] {
        let terminal = view.getTerminal()
        return (0..<terminal.rows).compactMap { terminal.getLine(row: $0)?.translateToString(trimRight: true) }
    }
    func pump() {
        if let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.001), inMode: .default, dequeue: true) { NSApp.sendEvent(next) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.001))
        view.displayIfNeeded()
    }
    func wait(_ condition: () -> Bool, timeout: Double) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline { pump() }
        return condition()
    }
    guard wait({ visible().contains { $0.contains("VISIBLE_READY>") } }, timeout: 2) else { check(false, "Visible interrupt fixture starts"); return }
    var receivedBytes = 0
    var parseTime: Double = 0
    var renderTime: Double = 0
    var renders = 0
    view.outputTimingProbe = { count, elapsed in receivedBytes += count; parseTime += elapsed }
    view.renderTimingProbe = { elapsed in renders += 1; renderTime += elapsed }
    view.send(txt: "while :; do cat interrupt-access.log; done\r")
    let start = ProcessInfo.processInfo.systemUptime
    _ = wait({ view.getTerminal().getTopVisibleRow() > 2000 }, timeout: 2)
    let loadUntil = Date().addingTimeInterval(1)
    while Date() < loadUntil { pump() }
    if scrollBack { view.scroll(toPosition: 0.25); pump() }
    let runningBeforeInterrupt = !(view.getTerminal().getScrollInvariantLine(row: view.getTerminal().historyCursorRow)?.translateToString(trimRight: true).contains("VISIBLE_READY>") ?? false)
    var queuedAt: TimeInterval = 0
    let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .control, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: "\u{3}", charactersIgnoringModifiers: "c", isARepeat: false, keyCode: 8)!
    queuedAt = ProcessInfo.processInfo.systemUptime
    NSApp.postEvent(event, atStart: false)
    // Drive the real AppKit event queue as well as dispatch/timer sources.
    let deadline = Date().addingTimeInterval(3)
    var returned = false
    while Date() < deadline && !returned {
        if let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.005), inMode: .default, dequeue: true) { NSApp.sendEvent(next) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.001))
        view.displayIfNeeded()
        returned = view.getTerminal().getScrollInvariantLine(row: view.getTerminal().historyCursorRow)?.translateToString(trimRight: true).contains("VISIBLE_READY>") ?? false
    }
    let latency = ProcessInfo.processInfo.systemUptime - queuedAt
    print(String(format: "VISIBLE_INTERRUPT raw=\(rawTransport) scrollBack=\(scrollBack) latency=%.4f elapsed=%.3f rows=%d", latency, ProcessInfo.processInfo.systemUptime - start, view.getTerminal().getTopVisibleRow()))
    print(String(format: "OUTPUT_PROFILE bytes=%d parse=%.3f render=%.3f frames=%d", receivedBytes, parseTime, renderTime, renders))
    check(view.priorityInterruptCount == 1, "Control-C is submitted before repaint through the persistent input channel (raw transport: \(rawTransport))")
    check(renders > 0, "Interrupt measurement includes actual window drawing")
    check(runningBeforeInterrupt && returned && latency < 0.15, "Real AppKit Control-C stops a unique highlighted access log within 150 ms (raw: \(rawTransport), scrollback: \(scrollBack))")
}

func runInterruptChecks() -> Never {
    _ = NSApplication.shared
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("termich-interrupt-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var failures = 0
    func check(_ condition: Bool, _ label: String) { print("\(condition ? "PASS" : "FAIL") \(label)"); if !condition { failures += 1 } }
    checkVisibleOutputInterrupt(in: directory, check: check)
    checkVisibleOutputInterrupt(in: directory, rawTransport: true, check: check)
    checkVisibleOutputInterrupt(in: directory, rawTransport: true, scrollBack: true, check: check)
    try? FileManager.default.removeItem(at: directory)
    exit(failures == 0 ? 0 : 1)
}
