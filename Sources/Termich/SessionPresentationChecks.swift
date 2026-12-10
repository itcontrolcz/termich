import Foundation

func checkSessionPresentation(in directory: URL, check: (Bool, String) -> Void) {
    func pump() { RunLoop.current.run(until: Date().addingTimeInterval(0.06)) }
    check(!SessionContext.localHostName.isEmpty && SessionContext.isLocalHost(SessionContext.localHostName),
          "Local endpoint recognition uses the kernel hostname without network resolution")
    let remote = Session(Connection(kind: "ssh", target: "backup-alias"))
    check(remote.displayName == "backup-alias", "Session labels prioritize the saved SSH target before any application title")
    remote.terminal.feed(text: "\u{1b}]2;mc [root@backup.example.test]:/data/snapshots\u{7}")
    pump()
    check(remote.displayName == "root@backup.example.test" && remote.displayDetail == "/data/snapshots · mc",
          "MC title events display the connected endpoint above the path and program")
    remote.terminal.feed(text: "\u{1b}]2;mc [root@nested.example.test]:/usr/local/etc\u{7}")
    pump()
    check(remote.displayName == "root@nested.example.test" && remote.displayDetail == "/usr/local/etc · mc" && remote.connection.target == "backup-alias",
          "Nested SSH host reports update display without changing saved connection or history identity")
    remote.title = "vim nginx.conf"
    check(remote.displayName == "root@nested.example.test" && remote.displayDetail == "/usr/local/etc · vim nginx.conf",
          "Program-only titles retain the last reported endpoint and directory")
    check(remote.displaySummary.contains("SSH · backup-alias") && remote.displaySummary.contains("/usr/local/etc"),
          "Connection tooltips retain the original alias and full reported path")
    remote.title = "root@other.example.test:~"
    check(remote.displayName == "root@other.example.test" && remote.displayDetail == "~", "Shell host reports replace stale MC host, directory and program")
    let local = Session(Connection(kind: "shell", target: "/bin/zsh"))
    local.workingDirectory = directory.path
    local.title = "mc [root@remote.example.test]:/remote/config"
    check(local.displayName == "root@remote.example.test" && local.displayDetail == "/remote/config · mc",
          "SSH started within a local shell displays its reported remote endpoint first")
    local.hostCurrentDirectoryUpdate(source: local.terminal, directory: "file://remote.example.test/remote/new%20path")
    pump()
    check(local.displayDetail == "/remote/new path · mc" && local.workingDirectory == directory.path,
          "Remote OSC 7 paths update display but never overwrite a local restart directory")
    local.hostCurrentDirectoryUpdate(source: local.terminal, directory: "file://localhost" + directory.path)
    pump()
    check(local.displayName == "localhost" && !local.context.reportsRemoteHost && local.workingDirectory == directory.path && !local.displayDetail.contains("mc"),
          "Returning to a local OSC 7 host clears stale remote program information")
    let fallback = Session(Connection(kind: "ssh", target: "production"))
    fallback.title = "mc"
    check(fallback.displayName == "production" && fallback.displayDetail == "mc", "Missing host reports keep the SSH alias as the primary label")
    var context = SessionContext()
    context.updateTitle("mc [root@2001:db8::1]:/etc")
    check(context.identity == "root@2001:db8::1" && context.directory == "/etc", "Connection title parsing preserves IPv6 endpoints")
    context.updateTitle("mc [uživatel@server.example.test]:/srv/data with spaces")
    check(context.identity == "uživatel@server.example.test" && context.directory == "/srv/data with spaces", "Connection title parsing preserves Unicode users and paths with spaces")
    context.updateTitle("/srv/current")
    check(context.directory == "/srv/current" && context.application == nil, "Path-only titles update secondary details without becoming a connection name")
    var promptContext = SessionContext()
    promptContext.updatePrompt("root@hyperion:~ # ")
    check(promptContext.identity == "root@hyperion" && promptContext.directory == "~", "Idle FreeBSD prompt identifies SSH started manually inside local zsh")
    promptContext.updatePrompt("root@hyperion:~ # ssh failed-server")
    promptContext.updatePrompt("Enter passphrase for key: ")
    promptContext.updatePrompt("www.example.test 192.0.2.1 GET /index 200")
    check(promptContext.identity == "root@hyperion", "Commands, authentication questions and log output cannot replace the endpoint")
    promptContext.updatePrompt("user@" + SessionContext.localHostName + " ~ ❯ ")
    check(!promptContext.reportsRemoteHost && promptContext.application == nil, "Returning to a local shell prompt clears the remote endpoint")
    promptContext.updatePrompt("[root@other.example.test /etc]# ")
    check(promptContext.identity == "root@other.example.test" && promptContext.directory == "/etc", "Bracketed prompts identify nested connections")
    let manual = Session(Connection(kind: "shell", target: "/bin/zsh"))
    manual.terminal.dataReceived(slice: Array("root@hyperion:~ # ".utf8)[...])
    let promptDeadline = Date().addingTimeInterval(1.2)
    while manual.displayName != "root@hyperion" && Date() < promptDeadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
    }
    check(manual.displayName == "root@hyperion" && manual.displayDetail == "~" && manual.connection.kind == "shell", "Native PTY output updates the visible host without changing the saved local connection")
    if manual.displayName != "root@hyperion" {
        print("PROMPT DIAGNOSTIC name=\(manual.displayName) detail=\(manual.displayDetail) cursor=\(manual.terminal.getTerminal().getCursorLocation()) text=\(manual.text)")
    }
    let suite = "TermichSessionLabels." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let store = Store(historyLocation: directory.appendingPathComponent("session-labels.json"), startInitial: false, preferences: preferences)
    store.sessions = [remote, local]
    store.query = "nested.example.test"
    check(store.matchingSessions.isEmpty, "Connection search does not retain an obsolete reported host")
    store.query = "other.example.test"
    check(store.matchingSessions.map(\.id) == [remote.id], "Connection search matches the displayed current endpoint")
    store.query = "backup-alias"
    check(store.matchingSessions.map(\.id) == [remote.id], "Original SSH aliases remain searchable after host display changes")
}
