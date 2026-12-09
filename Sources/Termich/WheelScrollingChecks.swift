import AppKit

func checkWheelScrolling(check: (Bool, String) -> Void) {
    var requests: [ScrollRequest] = []
    let wheel = WheelScrolling { requests.append($0) }
    func pump(_ duration: Double = 0.1) { RunLoop.current.run(until: Date().addingTimeInterval(duration)) }
    func local(_ delta: CGFloat, phase: NSEvent.Phase = [], momentum: NSEvent.Phase = []) {
        wheel.receive(delta: delta, precise: true, phase: phase, momentum: momentum,
                      application: false, lineHeight: 16, rows: 30)
    }
    local(16, phase: .began)
    for _ in 0..<500 { local(160) }
    pump()
    let delivered = requests.count
    check(delivered <= 2 && requests.allSatisfy { abs($0.amount) <= 15 }, "Fast wheel bursts produce bounded local updates instead of a queued scroll backlog")
    pump()
    check(requests.count == delivered, "Wheel scrolling adds no continuing animation or repeating timer after input stops")
    local(160)
    local(160)
    wheel.cancel()
    let stopped = requests.count
    local(160, momentum: .began)
    local(160, momentum: .changed)
    pump()
    check(requests.count == stopped, "Cancelling wheel scrolling discards pending updates and rejects remaining macOS momentum")
    local(-16, phase: .began)
    check(requests.last?.amount == 1, "A new gesture in the opposite direction responds immediately after cancellation")
    local(4, phase: .began)
    let fractional = requests.count
    local(4, phase: .ended)
    local(4, phase: .began)
    check(requests.count == fractional, "Fractional trackpad deltas do not leak across gesture boundaries")
    wheel.cancel()
    requests = []
    for index in 0..<500 {
        wheel.receive(delta: 500, precise: true, phase: index == 0 ? .began : .changed,
                      application: true, lineHeight: 16, rows: 30)
    }
    wheel.receive(delta: 0, precise: true, phase: .ended, application: true, lineHeight: 16, rows: 30)
    wheel.receive(delta: 500, precise: true, momentum: .began, application: true, lineHeight: 16, rows: 30)
    pump()
    check(requests.count <= 2 && requests.allSatisfy { abs($0.amount) <= 8 } && requests.reduce(0) { $0 + abs($1.amount) } > 1, "Fast application gestures preserve multi-line motion with bounded batches and no release momentum")

    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
    view.mouseModifierFlags = { [] }
    window.contentView = view
    defer { window.close() }
    var bytes: [UInt8] = []
    view.inputSink = { bytes += $0 }
    view.feed(text: (1...500).map { "WHEEL_\($0)\r\n" }.joined())
    func input(_ delta: CGFloat, phase: NSEvent.Phase = [], momentum: NSEvent.Phase = []) {
        view.wheelScrolling.receive(delta: delta, precise: true, phase: phase, momentum: momentum,
                                  application: view.applicationHandlesScroll, lineHeight: 16, rows: view.getTerminal().rows)
    }
    input(160, phase: .began)
    input(160)
    let click = NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 40, y: 100), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    view.mouseDown(with: click)
    let clicked = view.getTerminal().getTopVisibleRow()
    input(160, momentum: .began)
    pump()
    check(view.getTerminal().getTopVisibleRow() == clicked && bytes.isEmpty, "Clicking the terminal stops queued wheel motion without injecting shell commands")
    input(160, phase: .began)
    input(160)
    let home = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .function, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\u{f729}", charactersIgnoringModifiers: "\u{f729}", isARepeat: false, keyCode: 115)!
    view.keyDown(with: home)
    input(-160, momentum: .changed)
    pump()
    check(view.getTerminal().getTopVisibleRow() == 0 && bytes.isEmpty, "Home cancels pending wheel input and remaining momentum cannot move away from the top")
    view.feed(text: "\u{1b}[?1049h\u{1b}[?1002h\u{1b}[?1006h")
    bytes = []
    view.performScroll(ScrollRequest(amount: -100, fromWheel: true))
    check(String(decoding: bytes, as: UTF8.self).components(separatedBy: "[<64;").count == 9,
          "A wheel update sends a bounded eight MC mouse events even when its incoming amount is large")
}
