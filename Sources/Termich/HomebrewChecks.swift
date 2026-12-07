import Foundation

func checkHomebrewUpdates(in directory: URL, check: (Bool, String) -> Void) {
    check(HomebrewInstallation.detect([:]) == nil
        && HomebrewInstallation.detect(["TermichDistributionChannel": "homebrew", "TermichHomebrewPrefix": "/tmp/untrusted"]) == nil,
        "ZIP builds and unsupported prefixes cannot activate the Homebrew updater")
    let detected = HomebrewInstallation.detect(["TermichDistributionChannel": "homebrew", "TermichHomebrewPrefix": "/opt/homebrew"])
    check(detected?.executable.path == "/opt/homebrew/bin/brew" && detected?.application.path == "/opt/homebrew/opt/termich/Termich.app",
          "Homebrew builds use a stable app path independent of Cellar version")
    do {
        let prefix = directory.appendingPathComponent("mock-homebrew")
        let bin = prefix.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let executable = bin.appendingPathComponent("brew")
        let script = """
        #!/bin/sh
        printf '%s\\n' "$*" >> "$(dirname "$0")/calls"
        exit 0
        """
        try script.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let installation = HomebrewInstallation(prefix: prefix)
        let info = installation.application.appendingPathComponent("Contents/Info.plist")
        try FileManager.default.createDirectory(at: info.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "cz.itcontrol.termich", "CFBundleVersion": "999999", "CFBundleShortVersionString": "99.0.0", "TermichDistributionChannel": "homebrew", "TermichHomebrewPrefix": prefix.path], format: .xml, options: 0)
        try data.write(to: info)
        let updates = HomebrewUpdates(installation: installation)
        updates.start(); updates.start()
        let deadline = Date().addingTimeInterval(4)
        while updates.phase == .updating && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        let calls = try String(contentsOf: bin.appendingPathComponent("calls"))
        check(calls.components(separatedBy: .newlines).filter { !$0.isEmpty } == ["update", "upgrade --formula itcontrolcz/termich/termich"],
              "In-app Homebrew update refreshes metadata then upgrades only Termich; duplicate clicks are ignored")
        check(updates.phase == .ready && updates.installedBuild == "999999", "Verified newer Homebrew app becomes ready for an explicit restart")
        try "#!/bin/sh\nexit 8\n".write(to: executable, atomically: true, encoding: .utf8)
        let failed = HomebrewUpdates(installation: installation)
        failed.start()
        let failureDeadline = Date().addingTimeInterval(3)
        while failed.phase == .updating && Date() < failureDeadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        check(failed.phase == .failed && failed.installedBuild == nil, "Homebrew failure cannot schedule a restart or terminate sessions")
    } catch { check(false, "Homebrew update check: \(error)") }
}
