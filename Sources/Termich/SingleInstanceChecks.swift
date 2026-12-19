import Foundation
import Darwin

func checkSingleInstance(in directory: URL, check: (Bool, String) -> Void) {
    let path = directory.appendingPathComponent("instance-test.lock").path
    func child() throws -> (Process, Pipe) {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        process.arguments = ["--instance-lock-probe", path]
        process.standardOutput = pipe; process.standardError = Pipe()
        try process.run()
        return (process, pipe)
    }
    do {
        let (first, output) = try child()
        defer { if first.isRunning { first.terminate(); first.waitUntilExit() } }
        let ready = String(decoding: output.fileHandleForReading.availableData, as: UTF8.self).contains("locked")
        let (second, _) = try child(); second.waitUntilExit()
        check(ready && second.terminationStatus == 2, "Atomic instance lock rejects a second process")
        first.waitUntilExit()
        if let fd = SingleInstance.acquire(path) { close(fd); check(true, "Instance lock releases after normal exit") }
        else { check(false, "Instance lock releases after normal exit") }
        let (crashed, status) = try child()
        _ = status.fileHandleForReading.availableData
        crashed.terminate(); crashed.waitUntilExit()
        if let fd = SingleInstance.acquire(path) { close(fd); check(true, "Instance lock releases after process termination") }
        else { check(false, "Instance lock releases after process termination") }
    } catch { check(false, "Instance subprocess checks: \(error)") }
    let canonical = URL(fileURLWithPath: "/Users/example/Applications/Termich.app", isDirectory: true)
    check(LauncherLinks.launcher(application: canonical, homebrewPrefix: "/opt/homebrew").path == "/opt/homebrew/opt/termich/Termich.app"
          && LauncherLinks.launcher(application: canonical, homebrewPrefix: "/usr/local").path == "/usr/local/opt/termich/Termich.app"
          && LauncherLinks.launcher(application: canonical, homebrewPrefix: nil) == canonical,
          "Homebrew Dock launchers use a direct app bundle, while standalone installations retain their application path")
    let unrelated: [String: Any] = ["tile-data": ["bundle-identifier": "org.example.other", "file-label": "Termich", "book": Data([9])]]
    let old: [String: Any] = ["tile-data": ["bundle-identifier": SingleInstance.identifier, "book": Data([1]), "file-data": ["_CFURLString": "file:///opt/homebrew/Cellar/termich/0.17.19/Termich.app/"]]]
    let result = LauncherLinks.tiles([unrelated, old, old], canonical: canonical, recent: false)
    let data = result.last?["tile-data"] as? [String: Any]
    check(result.count == 2 && (result[0] as NSDictionary).isEqual(to: unrelated)
          && data?["book"] == nil && (data?["file-data"] as? [String: Any])?["_CFURLString"] as? String == canonical.absoluteString,
          "Dock repair deduplicates Termich and removes stale version bookmarks while preserving unrelated tiles")
    let pinned = LauncherLinks.tiles([unrelated], canonical: canonical, recent: false, pinIfMissing: true)
    let repinned = LauncherLinks.tiles(pinned, canonical: canonical, recent: false, pinIfMissing: true)
    check(pinned.count == 2 && repinned.count == 2 && (pinned[0] as NSDictionary).isEqual(to: unrelated)
          && ((pinned.last?["tile-data"] as? [String: Any])?["file-data"] as? [String: Any])?["_CFURLString"] as? String == canonical.absoluteString,
          "Explicit Dock pinning adds exactly one stable launcher and preserves other apps")
    check(LauncherLinks.tiles([unrelated, old], canonical: canonical, recent: true).count == 1, "Old Termich recent-app tiles are removed without disturbing other applications")
}
