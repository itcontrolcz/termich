import Foundation
import AppKit

func checkCommandHistory(in directory: URL, check: (Bool, String) -> Void) {
    let ranges = CommandHistory.matchRanges(in: "echo TEST test žluťoučký", query: "test")
    check(ranges.count == 2 && CommandHistory.matchRanges(in: "ŽLUŤOUČKÝ", query: "žluťoučký").count == 1,
          "History highlighting finds repeated matches and Unicode case variants")
    let suite = "TermichCommandHistory." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let url = directory.appendingPathComponent("command-history.sqlite")
    let local = Connection(kind: "shell", target: "/bin/zsh")
    let remote = Connection(kind: "ssh", target: "demo.example.test")
    let history = CommandHistory(url: url, preferences: preferences)
    check(CommandHistory.command(in: "root@demo:~ # grep example /etc/hosts") == "grep example /etc/hosts"
        && CommandHistory.command(in: "me@mac ~ % echo žluťoučký") == "echo žluťoučký"
        && CommandHistory.command(in: "[me@host ~]$ ls -la") == "ls -la", "Conservative history recognizes common remote and local shell prompts")
    check(CommandHistory.command(in: "Password: ") == nil
        && CommandHistory.command(in: "Enter passphrase for key: ") == nil
        && CommandHistory.command(in: "root@demo:~ #  private-command") == nil
        && CommandHistory.command(in: "arbitrary output") == nil,
        "Passwords, passphrases, leading-space commands and unrecognized lines are not captured")
    history.record("grep example /etc/hosts", connection: remote)
    history.record("echo žluťoučký", connection: local)
    history.enabled = false; history.record("disabled", connection: local)
    check(history.search("", connection: nil, limit: 200).count == 2, "History recording can be disabled without deleting earlier commands")
    let reopened = CommandHistory(url: url, preferences: preferences)
    check(reopened.search("example", connection: remote, limit: 200).first?.command == "grep example /etc/hosts"
        && reopened.search("žluťoučký", connection: local, limit: 200).first?.command == "echo žluťoučký",
        "Command history persists and searches across launches with per-connection filtering")
    check(reopened.search("", connection: nil, limit: 200).count == 2
        && reopened.search("' OR 1=1 --", connection: nil, limit: 200).isEmpty,
        "All-connection history and literal SQL-safe searching work")
    let store = Store(historyLocation: directory.appendingPathComponent("history-panel-connections.json"), startInitial: false, preferences: preferences, commandHistory: reopened)
    store.open(local)
    let sessionIDs = store.visibleIDs
    store.openCommandHistory()
    store.historyQuery = "grep"
    check(store.historyTabOpen && store.showCommandHistory && store.visibleIDs == sessionIDs,
          "Opening history occupies the content area without replacing live session panes")
    if let id = store.activeID { store.select(id) }
    check(!store.showCommandHistory && store.historyTabOpen && store.historyQuery == "grep",
          "Switching back to a connection preserves the history tab and query")
    store.openCommandHistory(); store.closeCommandHistory()
    check(!store.historyTabOpen && !store.showCommandHistory && store.visibleIDs == sessionIDs,
          "Closing the history tab leaves terminal layout intact")
        let browser = HistoryResults(history: reopened)
    browser.reload(query: "echo", target: nil)
    browser.reload(query: "grep", target: nil)
    RunLoop.current.run(until: Date().addingTimeInterval(0.35))
    check(!browser.loading && browser.entries.count == 1 && browser.entries.first?.command.hasPrefix("grep") == true,
          "Rapid live searches discard stale results and show only the latest matching query")
    let surface = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 300))
    surface.feed(text: "root@demo:~ # echo test")
    let row = surface.getTerminal().historyCursorRow
    check(surface.getTerminal().submittedHistoryLine(at: row) == nil, "An unsubmitted live line is not logged")
    surface.feed(text: "\r\nroot@demo:~ # ")
    check(surface.getTerminal().submittedHistoryLine(at: row).flatMap(CommandHistory.command) == "echo test", "History reads the accepted echoed line after Return rather than raw keystrokes")
    let wrapped = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 220, height: 300))
    let longCommand = "echo " + Array(repeating: "one two three ", count: 8).joined() + "end"
    wrapped.feed(text: "root@demo:~ # " + longCommand)
    let wrappedRow = wrapped.getTerminal().historyCursorRow
    wrapped.feed(text: "\r\nroot@demo:~ # ")
    check(wrapped.getTerminal().submittedHistoryLine(at: wrappedRow).flatMap(CommandHistory.command) == longCommand,
          "Wrapped command history preserves spaces across terminal columns")
    var observed: [String] = []
    let observedSurface = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 300))
    observedSurface.inputSink = { _ in }
    observedSurface.onCommandSubmitted = { observed.append($0) }
    observedSurface.feed(text: "root@demo:~ # ls -la")
    let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
    observedSurface.keyDown(with: enter)
    observedSurface.feed(text: "\r\noutput\r\nroot@demo:~ # ")
    RunLoop.current.run(until: Date().addingTimeInterval(0.15))
    check(observed == ["ls -la"], "Return captures the echoed command asynchronously through the actual input hook")
    surface.feed(text: "\u{1b}[?1049h")
    check(surface.getTerminal().submittedHistoryLine(at: row) == nil, "Full-screen application buffers are excluded from command capture")
    reopened.clear()
    check(reopened.search("", connection: nil, limit: 200).isEmpty, "The complete local command history can be deleted")
}
