import Foundation
import AppKit

func checkSessionFailures(in directory: URL, check: (Bool, String) -> Void) {
    let suite = "TermichSessionFailure." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let store = Store(historyLocation: directory.appendingPathComponent("failure-history.json"), startInitial: false, preferences: preferences)
    func waitForExit(_ session: Session) {
        let deadline = Date().addingTimeInterval(3)
        while !session.ended && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    for _ in 0..<3 {
        store.open(Connection(kind: "ssh", target: "diagnostic-fixture"))
        let failed = store.active!
        failed.started = true
        failed.terminal.startProcess(executable: "/bin/sh", args: ["-c", "printf 'Permission denied (publickey).\\n' >&2; exit 255"])
        waitForExit(failed)
        check(failed.exitCode == 255 && failed.failed && store.sessions.contains(where: { $0.id == failed.id }) && failed.text.contains("Permission denied (publickey)."),
              "Fast failing SSH retains its stderr output and decoded status 255 instead of flashing closed")
        failed.onReconnect?()
        check(store.active?.id != failed.id && store.active?.connection == failed.connection && store.active?.ended == false && !store.sessions.contains(where: { $0.id == failed.id }),
              "Reconnect replaces only the failed session with a fresh connection to the same target")
        if let fresh = store.active { store.close(fresh) }
    }
    store.open(Connection(kind: "shell", target: "/bin/sh"))
    let clean = store.active!
    clean.started = true
    clean.terminal.startProcess(executable: "/bin/sh", args: ["-c", "exit 0"])
    waitForExit(clean)
    check(clean.exitCode == 0 && !clean.failed && store.sessions.isEmpty, "Successful shell exit retains normal automatic closing")
    store.open(Connection(kind: "ssh", target: "missing-executable-fixture"))
    let missing = store.active!
    missing.started = true
    missing.terminal.startProcess(executable: "/no/such/termich-executable")
    waitForExit(missing)
    check(missing.exitCode == 127 && missing.failed && missing.text.contains("exec failed") && store.active?.id == missing.id,
          "Missing executable exits the child with status 127 and leaves an actionable error in the original application")
    if missing.exitCode != 127 || !missing.text.contains("exec failed") {
        print("MISSING EXEC DIAGNOSTIC status=\(String(describing: missing.exitCode)) ended=\(missing.ended) text=\(missing.text)")
    }
}

func runSSHLaunchDiagnostic(target: String) -> Never {
    _ = NSApplication.shared
    let session = Session(Connection(kind: "ssh", target: target))
    session.start()
    let deadline = Date().addingTimeInterval(3)
    while !session.ended && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
    print("Termich SSH launch: \(session.ended ? "ended" : "waiting for input")")
    print("Exit status: \(session.exitCode.map(String.init) ?? "not exited")")
    print(session.text.trimmingCharacters(in: .whitespacesAndNewlines))
    session.stop()
    exit(0)
}
