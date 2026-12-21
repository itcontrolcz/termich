import AppKit

func runSidebarReorderingChecks() -> Never {
    _ = NSApplication.shared
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("termich-sidebar-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let suite = "TermichSidebar." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let history = CommandHistory(url: directory.appendingPathComponent("commands.sqlite"), preferences: preferences, keyProvider: { Data(repeating: 0x42, count: 32) })
    let store = Store(historyLocation: directory.appendingPathComponent("connections.json"), startInitial: false, preferences: preferences, commandHistory: history)
    let a = Session(Connection(kind: "ssh", target: "alpha"))
    let b = Session(Connection(kind: "shell", target: "/bin/sh"))
    let c = Session(Connection(kind: "ssh", target: "alpha"))
    let d = Session(Connection(kind: "ssh", target: "delta"))
    store.sessions = [a,b,c,d]; store.selected = a.id; store.secondary = b.id
    store.additionalPanes = [c.id]; store.focusedRight = true; store.linkedScrollIDs = [a.id,b.id]
    let panes = store.visibleIDs, focus = store.activeID
    var failures = 0
    func check(_ ok: Bool, _ label: String) { print("\(ok ? "PASS" : "FAIL") \(label)"); if !ok { failures += 1 } }
    func ids(_ values: [Session]) -> [UUID] { values.map(\.id) }
    check(store.moveSession(a.id, relativeTo: d.id, after: true) && ids(store.sessions) == ids([b,c,d,a]), "Dragging the first connection below the last changes sidebar order")
    check(store.moveSession(a.id, relativeTo: b.id, after: false) && ids(store.sessions) == ids([a,b,c,d]), "Dragging upward inserts above the target row")
    store.query = "alpha"
    check(store.moveSession(c.id, relativeTo: a.id, after: false) && ids(store.matchingSessions) == ids([c,a]) && ids(store.sessions) == ids([c,a,b,d]), "Filtered lists reorder the chosen sessions while preserving hidden connections")
    check(store.sessions[0] === c && store.sessions[1] === a, "Two sessions using the same SSH alias remain separate live objects")
    check(store.visibleIDs == panes && store.activeID == focus && store.linkedScrollIDs == [a.id,b.id], "Reordering preserves focused terminal, split panes and linked scrolling")
    let order = ids(store.sessions)
    check(!store.moveSession(a.id, relativeTo: a.id, after: true) && !store.moveSession(UUID(), relativeTo: d.id, after: false) && ids(store.sessions) == order, "Dropping onto itself or a removed connection leaves the list unchanged")
    let drag = SidebarSessionDrag(), provider = drag.begin(a.id)
    check(provider.registeredTypeIdentifiers == [SidebarSessionDrag.type.identifier], "Sidebar drags expose only the private session identifier type, not terminal text or credentials")
    drag.clear()
    check(ids(store.sessions) == order && drag.source == nil && drag.target == nil, "Cancelling a drag leaves connection order unchanged")
    do {
        try store.saveUpdateWorkspace(source: "old", target: "new")
        let saved = try JSONDecoder().decode(UpdateWorkspace.self, from: Data(contentsOf: store.updateWorkspaceURL))
        check(saved.entries.map(\.connection) == store.sessions.map(\.connection) && saved.panes.map { store.sessions[$0].id } == panes, "Workspace restoration saves the new list order and unchanged pane assignments")
    } catch { check(false, "Saving reordered workspace: \(error)") }
    b.started = true
    b.terminal.startProcess(executable: "/bin/sh", args: ["-i"], environment: ["TERM=xterm-256color", "PS1=fixture# "], currentDirectory: directory.path)
    defer { b.terminal.terminateProcess() }
    _ = store.moveSession(b.id, relativeTo: d.id, after: true)
    b.terminal.send(txt: "printf '\\122\\105\\117\\122\\104\\105\\122\\055\\120\\124\\131\\055\\117\\113\\012'\r")
    let end = Date().addingTimeInterval(4)
    while !b.text.contains("REORDER-PTY-OK") && Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
    check(b.text.contains("REORDER-PTY-OK") && !b.ended && store.sessions.last === b, "The same running shell continues accepting commands after reordering")
    b.terminal.terminateProcess()
    exit(failures == 0 ? 0 : 1)
}
