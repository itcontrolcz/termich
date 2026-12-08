import Foundation
import AppKit

func checkLinkedScroll(in directory: URL, check: (Bool, String) -> Void) {
    let suite = "TermichScrollChecks." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let store = Store(historyLocation: directory.appendingPathComponent("scroll-history.json"), startInitial: false, preferences: preferences)
    store.preferredShell = "/bin/sh"; store.openDefaultShell(); store.setPaneCount(3)
    let a = store.visibleSessions[0], b = store.visibleSessions[1], c = store.visibleSessions[2]
    let output = (1...200).map { "LINE_\($0)\r\n" }.joined()
    for session in [a, b, c] { session.terminal.feed(text: output) }
    var aBytes = Data(), bBytes = Data()
    a.terminal.inputSink = { aBytes.append(contentsOf: $0) }
    b.terminal.inputSink = { bBytes.append(contentsOf: $0) }
    store.linkedScrollIDs = [a.id, b.id]
    let oldA = a.terminal.getTerminal().getTopVisibleRow(), oldB = b.terminal.getTerminal().getTopVisibleRow(), oldC = c.terminal.getTerminal().getTopVisibleRow()
    store.handleScroll(from: a, request: ScrollRequest(amount: -7))
    check(a.terminal.getTerminal().getTopVisibleRow() == oldA - 7 && b.terminal.getTerminal().getTopVisibleRow() == oldB - 7 && c.terminal.getTerminal().getTopVisibleRow() == oldC, "Linked histories move by equal rows; unselected pane stays still")
    check(aBytes.isEmpty && bBytes.isEmpty, "History scrolling sends no input to shells")
    store.handleScroll(from: a, request: ScrollRequest(amount: -1, boundary: .top))
    check(a.terminal.getTerminal().getTopVisibleRow() == 0 && b.terminal.getTerminal().getTopVisibleRow() == 0 && c.terminal.getTerminal().getTopVisibleRow() == oldC,
          "Linked Home jumps linked histories to the beginning and leaves unlinked panes unchanged")
    store.handleScroll(from: a, request: ScrollRequest(amount: 1, boundary: .bottom))
    check(a.terminal.getTerminal().getTopVisibleRow() == oldA && b.terminal.getTerminal().getTopVisibleRow() == oldB && aBytes.isEmpty && bBytes.isEmpty,
          "Linked End returns linked histories to live output without broadcasting shell input")
    store.toggleScrollLink(b.id)
    let beforeB = b.terminal.getTerminal().getTopVisibleRow()
    store.handleScroll(from: a, request: ScrollRequest(amount: -3))
    check(b.terminal.getTerminal().getTopVisibleRow() == beforeB, "Unlink stops shared scrolling immediately")
    store.linkedScrollIDs = [a.id, b.id]
    a.terminal.send(txt: "typed-only-here")
    check(String(decoding: aBytes, as: UTF8.self) == "typed-only-here" && bBytes.isEmpty, "Typed input is never broadcast to linked panes")
    aBytes = Data(); bBytes = Data()
    a.terminal.feed(text: "\u{1B}[?1049h")
    store.handleScroll(from: a, request: ScrollRequest(amount: 3))
    check(String(decoding: aBytes, as: UTF8.self) == "\u{1B}[6~" && bBytes.isEmpty, "Editor without mouse uses one PageDown; shell receives no navigation bytes")
    a.terminal.feed(text: "\u{1B}[?1049l\u{1B}[?1000h\u{1B}[?1006h")
    b.terminal.feed(text: "\u{1B}[?1000h\u{1B}[?1006h")
    aBytes = Data(); bBytes = Data()
    store.handleScroll(from: a, request: ScrollRequest(amount: -2, x: 0.25, y: 0.5))
    check(aBytes == bBytes && String(decoding: aBytes, as: UTF8.self).contains("[<64;"), "Mouse-aware applications receive equal wheel events")
    aBytes = Data(); bBytes = Data()
    store.handleScroll(from: a, request: ScrollRequest(amount: -100, fromWheel: true, isMomentum: true))
    check(aBytes.isEmpty && bBytes.isEmpty, "Linked applications receive no inertial wheel input after release")
    for _ in 0..<100 { store.handleScroll(from: a, request: ScrollRequest(amount: -100, fromWheel: true)) }
    check(String(decoding: aBytes, as: UTF8.self).components(separatedBy: "[<64;").count == 2 && aBytes == bBytes,
          "Linked application wheel bursts are rate-limited to one event per update")
    store.setPaneCount(1)
    aBytes = Data(); bBytes = Data()
    store.handleScroll(from: a, request: ScrollRequest(amount: 1))
    check(bBytes.isEmpty, "Hidden linked sessions receive no wheel input")
    store.close(b)
    check(!store.linkedScrollIDs.contains(b.id), "Closing session removes its scroll link")
}

func checkEditorScroll(in directory: URL, check: (Bool, String) -> Void) {
    let file = directory.appendingPathComponent("scroll-config.txt")
    let contents = (1...300).map { String(format: "CFG_%04d=value_%04d", $0, $0) }.joined(separator: "\n") + "\n"
    do { try contents.write(to: file, atomically: true, encoding: .utf8) } catch { check(false, "Editor scroll fixture"); return }
    let viewers: [(String, String, [String], String)] = [
        ("Vim", "/usr/bin/vi", ["-u", "NONE", "-i", "NONE", "-n", "-N", "-R", "-c", "set nowrap mouse=", file.path], ":q!\r"),
        ("macOS nano/Pico", "/usr/bin/nano", ["-v", file.path], "\u{18}"),
        ("mc viewer", "/opt/homebrew/bin/mc", ["--nosubshell", "-v", file.path], "\u{1B}[21~")
    ]
    for (name, executable, args, quit) in viewers where FileManager.default.isExecutableFile(atPath: executable) {
        let suite = "TermichEditorScroll." + UUID().uuidString
        let preferences = UserDefaults(suiteName: suite)!
        let home = directory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        var env = ProcessInfo.processInfo.environment
        env["HOME"] = home.path; env["TERM"] = "xterm-256color"; env["LC_ALL"] = "en_US.UTF-8"
        env["XDG_CONFIG_HOME"] = home.appendingPathComponent("config").path
        env["XDG_CACHE_HOME"] = home.appendingPathComponent("cache").path
        env["XDG_DATA_HOME"] = home.appendingPathComponent("data").path
        env.removeValue(forKey: "COLUMNS"); env.removeValue(forKey: "LINES")
        let store = Store(historyLocation: home.appendingPathComponent("history.json"), startInitial: false, preferences: preferences)
        store.openDefaultShell(); store.setPaneCount(2)
        let pair = store.visibleSessions
        for session in pair {
            session.started = true
            session.terminal.startProcess(executable: executable, args: args, environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: home.path)
        }
        func pump(_ time: Double) { RunLoop.current.run(until: Date().addingTimeInterval(time)) }
        func viewport(_ session: Session) -> String {
            let terminal = session.terminal.getTerminal()
            return (0..<terminal.rows).map { terminal.getLine(row: $0)?.translateToString(trimRight: true) ?? "" }.joined(separator: "\n")
        }
        func firstLine(_ session: Session) -> Int? {
            let text = viewport(session)
            guard let match = text.range(of: "CFG_[0-9]{4}=", options: .regularExpression) else { return nil }
            return Int(text[match].dropFirst(4).prefix(4))
        }
        pump(0.7)
        store.linkedScrollIDs = Set(pair.map(\.id))
        let before = pair.map { firstLine($0) }
        store.handleScroll(from: pair[0], request: ScrollRequest(amount: 1, page: true))
        pump(0.35)
        let after = pair.map { firstLine($0) }
        let success = before.allSatisfy { $0 == 1 } && after[0] != nil && after[0] == after[1] && after[0]! > 1
        check(success, "Actual \(name): both configurations page down together")
        if !success {
            try? ("BEFORE \(before) AFTER \(after)\n" + pair.map { viewport($0) }.joined(separator: "\n---\n")).write(to: directory.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-") + "-debug.txt"), atomically: true, encoding: .utf8)
            print("EDITOR DEBUG \(name): before=\(before) after=\(after) alternate=\(pair.map { $0.terminal.getTerminal().isCurrentBufferAlternate })")
        }
        store.handleScroll(from: pair[0], request: ScrollRequest(amount: 3, fromWheel: true))
        pump(0.35)
        let wheel = pair.map { firstLine($0) }
        check(wheel[0] != nil && wheel[0] == wheel[1] && wheel[0]! > (after[0] ?? 0), "Actual \(name): linked wheel scrolls both configurations")
        store.handleScroll(from: pair[0], request: ScrollRequest(amount: -1, page: true))
        pump(0.35)
        let up = pair.map { firstLine($0) }
        check(up[0] != nil && up[0] == up[1] && up[0]! < (wheel[0] ?? 0), "Actual \(name): linked PageUp moves both back")
        for session in pair { session.terminal.send(txt: quit) }
        pump(0.2)
        for session in pair { session.stop() }
        pump(0.1)
        preferences.removePersistentDomain(forName: suite)
    }
    check((try? String(contentsOf: file)) == contents, "Linked editor navigation leaves files unchanged")
}
