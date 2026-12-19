import AppKit
import SwiftUI

func checkContentComparison(check: (Bool, String) -> Void) {
    func lines(_ values: [String]) -> [ComparisonLine] { values.enumerated().map { .init(text: $0.element, screenRows: [$0.offset]) } }
    let source = ["first", "", "příliš žluťoučký kůň", "last"]
    let shifted = ContentComparison.compare(lines(source), lines(["first", "INSERTED", "", "příliš žluťoučký kůň", "last"]), ignoreWhitespace: false)
    check(shifted.matches == 4 && shifted.differences == 1 && shifted.left.values.allSatisfy { $0 == .same } && shifted.right[1] == .rightOnly && shifted.right[3] == .same, "Inserted lines do not mark shifted matching content as changed")
    let removed = ContentComparison.compare(lines(["a", "removed", "b"]), lines(["a", "b"]), ignoreWhitespace: false)
    check(removed.matches == 2 && removed.left[1] == .leftOnly && removed.right.values.allSatisfy { $0 == .same }, "Deleted lines preserve subsequent content matches")
    let edited = ContentComparison.compare(lines(["value=1"]), lines(["value=2"]), ignoreWhitespace: false)
    check(edited.differences == 1 && edited.left[0] == .changed && edited.right[0] == .changed, "Actual text changes are marked on both sides")
    let combined = ContentComparison.compare(lines(["workers=4"]), lines(["# comment", "workers=8"]), ignoreWhitespace: false)
    check(combined.left[0] == .changed && combined.right[0] == .rightOnly && combined.right[1] == .changed, "Inserted comments do not misalign the changed values of matching directives")
    let repeated = ContentComparison.compare(lines(["a", "", "b"]), lines(["a", "", "", "b"]), ignoreWhitespace: false)
    check(repeated.matches == 3 && repeated.differences == 1, "Repeated blank lines are aligned without cascading false differences")
    let reordered = ContentComparison.compare(lines(["a", "b"]), lines(["b", "a"]), ignoreWhitespace: false)
    check(reordered.differences > 0, "Reordering meaningful lines remains a real difference")
    check(ContentComparison.compare(lines([" x = 1"]), lines(["x=1"]), ignoreWhitespace: false).differences == 1 && ContentComparison.compare(lines([" x = 1"]), lines(["x=1"]), ignoreWhitespace: true).differences == 0, "Whitespace is significant unless explicitly ignored")
    let wrapped = ContentComparison.compare([.init(text: "abcdef", screenRows: [1,2])], [.init(text: "abcdef", screenRows: [3])], ignoreWhitespace: false)
    check(wrapped.left[1] == .same && wrapped.left[2] == .same && wrapped.right[3] == .same, "Matching logical lines color every wrapped screen row")
}

func checkPanelComparison(in directory: URL, screenshot: String? = nil, check: (Bool, String) -> Void) {
    let suite = "TermichPanelComparison." + UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    let history = CommandHistory(url: directory.appendingPathComponent("comparison.sqlite"), preferences: prefs, keyProvider: { Data(repeating: 0x42, count: 32) })
    let store = Store(historyLocation: directory.appendingPathComponent("comparison-connections.json"), startInitial: false, preferences: prefs, commandHistory: history)
    store.open(Connection(kind: "ssh", target: "left.example.test")); let left = store.active!; left.started = true
    store.open(Connection(kind: "ssh", target: "right.example.test")); let right = store.active!; right.started = true
    store.selected = left.id; store.secondary = right.id
    let root = VStack(spacing: 0) {
        HStack { Text("TERMICH").font(.headline); Spacer(); PanelDiffButton(store: store, model: store.comparison) }.padding(14)
        TerminalSplit(store: store)
    }.environment(\.applicationTheme, ThemeCatalog.find("nord")).environment(\.terminalTheme, store.theme)
    let host = NSHostingView(rootView: root.frame(width: 1400, height: 650))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1400, height: 650), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: .darkAqua); window.contentView = host
    window.orderFront(nil); host.layoutSubtreeIfNeeded()
    defer { store.comparison.stop(); window.contentView = nil; window.close() }
    RunLoop.current.run(until: Date().addingTimeInterval(0.2)); host.layoutSubtreeIfNeeded()
    func feed(_ session: Session, _ values: [String]) {
        let t = session.terminal.getTerminal()
        session.terminal.feed(text: "\u{1b}[?1049h\u{1b}[?25l\u{1b}[37;44m\u{1b}[2J\u{1b}[H/etc/\(session.connection.target).conf   status")
        for (i, text) in values.enumerated() { session.terminal.feed(text: "\u{1b}[\(i + 2);1H" + text) }
        session.terminal.feed(text: "\u{1b}[\(t.rows);1H1Help 2UnWrap 3Quit 10Quit")
    }
    let leftText = ["# Configuration", "workers=4", "", "listen=127.0.0.1:8080", "enabled=yes"]
    let rightText = ["# Configuration", "# inserted comment", "workers=8", "", "listen=127.0.0.1:8080", "enabled=yes"]
    feed(left, leftText); feed(right, rightText)
    var sent: [UInt8] = []
    left.terminal.inputSink = { sent += $0 }; right.terminal.inputSink = { sent += $0 }
    func wait(_ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(3)
        while !condition() && Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
        return condition()
    }
    func pixels(_ view: TerminalSurface) -> (Data, NSBitmapImageRep?) {
        let w = Int(view.bounds.width), h = Int(view.bounds.height)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return (Data(), nil) }
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.cgContext.textMatrix = .identity; view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()
        return (Data(bytes: bitmap.bitmapData!, count: bitmap.bytesPerRow * bitmap.pixelsHigh), bitmap)
    }
    let baseline = pixels(left.terminal).0
    left.terminal.selectAll(); let copied = left.terminal.getSelection(); left.terminal.selectNone()
    store.comparison.toggle()
    let colored = wait { !left.terminal.comparisonStyles.isEmpty && !right.terminal.comparisonStyles.isEmpty }
    check(colored && store.comparison.matches == 4 && store.comparison.differences == 2, "Diff button compares the two visible MC content panes and counts real edits")
    check(left.terminal.comparisonStyles[0] == nil && left.terminal.comparisonStyles[left.terminal.getTerminal().rows - 1] == nil, "MC filename/status and function-key bars are excluded from comparison")
    let color = left.terminal.comparisonStyles[4]?.background
    check(color == PanelComparison.style(.same).background && right.terminal.comparisonStyles[5]?.background == color, "Matching lines stay green even at different screen row numbers")
    check(pixels(left.terminal).0 != baseline, "Native terminal rendering visibly applies diff colors")
    left.terminal.selectAll(); check(left.terminal.getSelection() == copied, "Diff colors leave copied text unchanged"); left.terminal.selectNone()
    check(sent.isEmpty, "Comparing panes sends no commands or editing keys to either server")
    if let screenshot {
        let lhs = pixels(left.terminal).1!, rhs = pixels(right.terminal).1!
        let width = lhs.pixelsWide + rhs.pixelsWide + 8, height = max(lhs.pixelsHigh, rhs.pixelsHigh)
        if let combined = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: combined)
            NSColor.darkGray.setFill(); NSRect(x: 0, y: 0, width: width, height: height).fill()
            lhs.draw(in: NSRect(x: 0, y: 0, width: lhs.pixelsWide, height: lhs.pixelsHigh))
            rhs.draw(in: NSRect(x: lhs.pixelsWide + 8, y: 0, width: rhs.pixelsWide, height: rhs.pixelsHigh))
            NSGraphicsContext.restoreGraphicsState()
            try? combined.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: screenshot))
        }
    }
    store.comparison.stop()
    check(left.terminal.comparisonStyles.isEmpty && pixels(left.terminal).0 == baseline, "Closing Diff restores the original terminal colors exactly")
    feed(right, leftText); store.comparison.toggle()
    check(wait { store.comparison.differences == 0 && !left.terminal.comparisonStyles.isEmpty }, "Diff detects identical content with different MC status headers")
    let change = "\u{1b}[3;1Hworkers=9"
    right.terminal.dataReceived(slice: Array(change.utf8)[...])
    check(wait { store.comparison.differences > 0 }, "Active Diff refreshes when visible terminal content changes")
    store.secondary = nil
    check(wait { !store.comparison.active && left.terminal.comparisonStyles.isEmpty }, "Removing a comparison pane clears highlights instead of leaving stale diff colors")
    store.secondary = right.id
    host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.15))
    var env = ProcessInfo.processInfo.environment
    let home = directory.appendingPathComponent("comparison-mc-home")
    try! FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    env["HOME"] = home.path; env["TERM"] = "xterm-256color"; env["LC_ALL"] = "en_US.UTF-8"
    env["XDG_CONFIG_HOME"] = home.appendingPathComponent("config").path
    env["XDG_CACHE_HOME"] = home.appendingPathComponent("cache").path
    env["XDG_DATA_HOME"] = home.appendingPathComponent("data").path
    env.removeValue(forKey: "COLUMNS"); env.removeValue(forKey: "LINES")
    for (index, session) in [left, right].enumerated() {
        let file = home.appendingPathComponent(index == 0 ? "left.conf" : "right.conf")
        let values = ["COMPARE_FILE_START", "same=one"] + (index == 0 ? [] : ["inserted=yes"]) + ["same=two", "COMPARE_FILE_END"]
        try! values.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        session.terminal.inputSink = nil
        session.terminal.feed(text: "\u{1b}c")
        session.terminal.startProcess(executable: "/opt/homebrew/bin/mc", args: ["--nosubshell"] + (index == 1 ? ["-X"] : []) + ["-v", file.path], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: home.path)
    }
    let mcReady = wait { [left, right].allSatisfy { session in
        ComparisonSnapshot.capture(session.terminal)?.lines.first?.text == "COMPARE_FILE_START" && ComparisonSnapshot.capture(session.terminal)?.lines.contains(where: { $0.text == "COMPARE_FILE_END" }) == true
    } }
    store.comparison.toggle()
    check(mcReady && wait { store.comparison.matches == 4 && store.comparison.differences == 1 }, "Actual MC viewers compare file contents while ignoring their different status bars and aligning an inserted line")
    store.comparison.stop()
    store.sessions.forEach { store.close($0) }
}

func runPanelComparisonChecks() -> Never {
    _ = NSApplication.shared
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("termich-comparison-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var failures = 0
    func check(_ ok: Bool, _ label: String) { print("\(ok ? "PASS" : "FAIL") \(label)"); if !ok { failures += 1 } }
    checkContentComparison(check: check)
    checkPanelComparison(in: dir, screenshot: "/private/tmp/termich-comparison-preview.png", check: check)
    try? FileManager.default.removeItem(at: dir)
    exit(failures == 0 ? 0 : 1)
}
