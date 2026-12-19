import AppKit
@_spi(TermichInput) import SwiftTerm

func checkForegroundSSH(in dir: URL, check: (Bool, String) -> Void) {
    check(SSHConnectionContext.parse(["ssh", "-vv", "-p2222", "-l", "root", "-L", "9090:localhost:80", "fixture-host", "remote-command"]) == SSHConnectionContext(target: "fixture-host", options: ["-p", "2222", "-l", "root"]), "Foreground SSH parsing retains connection identity options and drops forwarding and the original remote command")
    check(SSHConnectionContext.parse(["cat", "ssh", "fixture-host"]) == nil && SSHConnectionContext.parse(["ssh", "-p"]) == nil, "Non-SSH programs and incomplete arguments cannot establish a remote identity")
    let suite = "TermichForeground." + UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    let history = CommandHistory(url: dir.appendingPathComponent("foreground.sqlite"), preferences: prefs, keyProvider: { Data(repeating: 0x42, count: 32) })
    let store = Store(historyLocation: dir.appendingPathComponent("foreground.json"), startInitial: false, preferences: prefs, commandHistory: history)
    store.open(Connection(kind: "shell", target: "/bin/zsh"))
    let session = store.active!; session.started = true
    session.title = "fixture@localhost:~"
    var env = ProcessInfo.processInfo.environment
    env["HOME"] = dir.path; env["TERM"] = "xterm-256color"; env["ZDOTDIR"] = dir.path
    session.terminal.startProcess(executable: "/bin/zsh", args: ["-f"], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: dir.path)
    defer { session.terminal.send(txt: "\u{3}"); session.terminal.terminateProcess() }
    func until(_ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(4)
        while !condition() && Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
        return condition()
    }
    RunLoop.current.run(until: Date().addingTimeInterval(0.15))
    // The real SSH client never contacts a server: its transport is a local sleep.
    session.terminal.send(txt: "/usr/bin/ssh -F /dev/null -o 'ProxyCommand=/bin/sleep 15' fixture-host.invalid\r")
    let found = until { session.refreshForegroundSSH(); return session.displayName == "fixture-host.invalid" }
    session.terminal.feed(text: "\r\n# ")
    check(found && session.foregroundSSH?.target == "fixture-host.invalid" && session.terminal.historySearch.target == "ssh:fixture-host.invalid" && session.displayDetail == "SSH · fixture-host.invalid", "A real foreground SSH client identifies a manually connected server and history scope even when its prompt is only #")
    session.terminal.send(txt: "\u{3}")
    check(until { session.refreshForegroundSSH(); return session.foregroundSSH == nil && session.terminal.historySearch.target == "shell:/bin/zsh" } && session.displayName == "fixture@localhost", "Leaving SSH restores the local label and local history scope")
}

