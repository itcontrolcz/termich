import AppKit
import Darwin

/// Keep the descriptor open for the process lifetime. Never unlink the lock:
/// another process may already be waiting on that inode.
enum SingleInstance {
    private static var descriptor: Int32 = -1
    static let identifier = "cz.itcontrol.termich"
    static func activate(_ application: NSRunningApplication) {
        application.unhide()
        application.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
    }
    static func acquire(_ path: String) -> Int32? {
        let fd = open(path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { return nil }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { close(fd); return nil }
        return fd
    }
    static func enforce() {
        let me = getpid()
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: identifier).filter { $0.processIdentifier != me && !$0.isTerminated }
        // Existing releases have no lock. Preserve their live sessions and
        // activate the newest running copy instead of opening another window.
        let legacy = others.filter { app in
            guard let url = app.bundleURL else { return true }
            return Bundle(url: url)?.object(forInfoDictionaryKey: "TermichSingleInstance") as? Bool != true
        }
        if let app = legacy.max(by: { build($0.bundleURL) < build($1.bundleURL) }) {
            activate(app); exit(0)
        }
        // Opening an old managed copy must resolve to the current opt version.
        let current = Bundle.main.bundleURL.resolvingSymlinksInPath()
        for prefix in ["/opt/homebrew", "/usr/local"] {
            let latest = URL(fileURLWithPath: prefix + "/opt/termich/Termich.app").resolvingSymlinksInPath()
            if latest != current, Bundle(url: latest)?.bundleIdentifier == identifier, build(latest) > build(current) {
                NSWorkspace.shared.openApplication(at: latest, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                    DispatchQueue.main.async {
                        if let error { fail(error.localizedDescription) }
                        exit(0)
                    }
                }
                RunLoop.current.run()
                exit(0)
            }
        }
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Termich/Run", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch { fail(error.localizedDescription) }
        let path = directory.appendingPathComponent("instance.lock").path
        if let fd = acquire(path) {
            descriptor = fd
            let pid = Array("\(me)\n".utf8)
            _ = ftruncate(fd, 0)
            pid.withUnsafeBytes { bytes in _ = write(fd, bytes.baseAddress, bytes.count) }
            return
        }
        let pid = (try? String(contentsOfFile: path, encoding: .utf8)).flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if let pid, let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == identifier { activate(app); exit(0) }
        if let app = others.first { activate(app); exit(0) }
        fail("Termich could not acquire its application lock. Please try opening it again.")
    }
    static func build(_ url: URL?) -> Int {
        guard let url else { return 0 }
        return Int(Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0") ?? 0
    }
    private static func fail(_ message: String) -> Never {
        let alert = NSAlert(); alert.messageText = "Termich"; alert.informativeText = message; alert.runModal(); exit(1)
    }
}
