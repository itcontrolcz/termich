import AppKit

func runEndedConnectionsChecks() -> Never {
    _ = NSApplication.shared
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("termich-ended-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let suite = "TermichEnded." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    let history = CommandHistory(url: directory.appendingPathComponent("history.sqlite"), preferences: preferences, keyProvider: { Data(repeating: 0x42, count: 32) })
    let store = Store(historyLocation: directory.appendingPathComponent("connections.json"), startInitial: false, preferences: preferences, commandHistory: history)
    var failures = 0
    func check(_ ok: Bool, _ label: String) { print("\(ok ? "PASS" : "FAIL") \(label)"); if !ok { failures += 1 } }
    let endedA = Session(Connection(kind: "ssh", target: "ended-a.example.test"))
    let liveA = Session(Connection(kind: "shell", target: "/bin/sh"))
    let endedB = Session(Connection(kind: "ssh", target: "ended-b.example.test"))
    let liveB = Session(Connection(kind: "ssh", target: "live-b.example.test"))
    endedA.ended = true; endedA.exitCode = 255; endedB.ended = true; endedB.exitCode = 1
    store.sessions = [endedA, liveA, endedB, liveB]
    store.selected = endedA.id; store.secondary = liveA.id; store.additionalPanes = [endedB.id, liveB.id]
    store.focusedRight = true; store.linkedScrollIDs = [endedA.id, liveA.id, endedB.id]
    store.pendingClose = endedB; store.historyTabOpen = true; store.showCommandHistory = true
    store.query = "live"
    liveA.started = true
    liveA.terminal.startProcess(executable: "/bin/sh", args: ["-i"], environment: ["TERM=xterm-256color", "PS1=fixture# "], currentDirectory: directory.path)
    check(store.endedSessionCount == 2, "Cleanup count includes ended connections hidden by the sidebar filter")
    store.closeEndedSessions()
    check(store.sessions.count == 2 && store.sessions[0] === liveA && store.sessions[1] === liveB, "One action removes all ended entries and retains the same live sessions in order")
    check(store.visibleIDs == [liveA.id, liveB.id] && store.activeID == liveA.id, "Cleanup retains live panes and active input focus")
    check(store.linkedScrollIDs == [liveA.id] && store.pendingClose == nil, "Removed sessions cannot remain linked or pending closure")
    check(store.historyTabOpen && store.showCommandHistory, "The command history tab is retained")
    liveA.terminal.send(txt: "printf '\\103\\114\\105\\101\\116\\125\\120\\055\\120\\124\\131\\055\\117\\113\\012'\r")
    let deadline = Date().addingTimeInterval(4)
    while !liveA.text.contains("CLEANUP-PTY-OK") && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
    check(liveA.text.contains("CLEANUP-PTY-OK") && !liveA.ended, "The live shell still accepts commands after bulk cleanup")
    let ids = store.sessions.map(\.id); store.closeEndedSessions()
    check(store.endedSessionCount == 0 && store.sessions.map(\.id) == ids, "Cleanup with no ended sessions is a no-op")
    liveA.terminal.terminateProcess()
    let onlyEnded = Session(Connection(kind: "ssh", target: "ended-only.example.test")); onlyEnded.ended = true
    store.sessions = [onlyEnded]; store.selected = onlyEnded.id; store.secondary = nil; store.additionalPanes = []
    store.closeEndedSessions()
    check(store.sessions.isEmpty && store.visibleIDs.isEmpty && store.activeID == nil, "Removing the last ended connection leaves a valid empty workspace")
    preferences.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: directory)
    exit(failures == 0 ? 0 : 1)
}
