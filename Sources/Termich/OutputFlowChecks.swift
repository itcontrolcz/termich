import AppKit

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
