import Foundation

func checkHomebrewUpdates(in directory: URL, check: (Bool, String) -> Void) {
    check(HomebrewInstallation.detect([:]) == nil
        && HomebrewInstallation.detect(["TermichDistributionChannel": "homebrew", "TermichHomebrewPrefix": "/tmp/untrusted"]) == nil,
        "ZIP builds and unsupported prefixes cannot activate the Homebrew updater")
    let detected = HomebrewInstallation.detect(["TermichDistributionChannel": "homebrew", "TermichHomebrewPrefix": "/opt/homebrew"])
    check(detected?.executable.path == "/opt/homebrew/bin/brew" && detected?.application.path == "/opt/homebrew/opt/termich/Termich.app",
          "Homebrew builds use a stable app path independent of Cellar version")
    do {
        let payload = Data(#"{"formulae":[{"name":"termich","installed_versions":["1"],"current_version":"2"},{"name":"--all","current_version":"2"},{"name":"pinned-tool","installed_versions":["1"],"current_version":"2","pinned":true}],"casks":[{"token":"browser-beta","name":["Browser Beta"],"installed_versions":["1"],"current_version":"2"}]}"#.utf8)
        let parsed = try HomebrewPackage.parse(payload)
        check(parsed.map(\.name) == ["browser-beta", "pinned-tool"] && parsed.last?.pinned == true,
              "Package offers parse formulae and casks, retain pins, exclude Termich and reject command-option names")
    } catch { check(false, "Homebrew package JSON parser") }
    do {
        let prefix = directory.appendingPathComponent("mock-homebrew")
        let bin = prefix.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let executable = bin.appendingPathComponent("brew")
        let script = """
        #!/bin/sh
        printf '%s\\n' "$*" >> "$(dirname "$0")/calls"
        if [ "$1" = outdated ]; then printf '%s\\n' '{"formulae":[{"name":"example-tool","installed_versions":["1.0"],"current_version":"2.0","pinned":false}],"casks":[]}'; fi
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
        let packagesDeadline = Date().addingTimeInterval(3)
        while updates.packages.busy && Date() < packagesDeadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        let calls = try String(contentsOf: bin.appendingPathComponent("calls"))
        check(calls.components(separatedBy: .newlines).filter { !$0.isEmpty } == ["update", "upgrade --formula itcontrolcz/termich/termich", "outdated --json=v2"],
              "In-app Homebrew update refreshes metadata then upgrades only Termich; duplicate clicks are ignored")
        check(updates.packages.packages.count == 1 && updates.packages.selected.isEmpty,
              "Other outdated packages are offered with nothing selected or upgraded automatically")
        updates.packages.selected = [updates.packages.packages.first?.id ?? ""]
        updates.packages.upgradeSelected()
        let upgradeDeadline = Date().addingTimeInterval(3)
        while updates.packages.busy && Date() < upgradeDeadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        let packageCalls = try String(contentsOf: bin.appendingPathComponent("calls"))
        check(packageCalls.contains("upgrade --formula example-tool\n") && !packageCalls.contains("upgrade\n"),
              "Additional Homebrew upgrades use only explicitly selected package names")
        check(updates.phase == .ready && updates.installedBuild == "999999", "Verified newer Homebrew app becomes ready for an explicit restart")
        try "#!/bin/sh\nexit 8\n".write(to: executable, atomically: true, encoding: .utf8)
        let failed = HomebrewUpdates(installation: installation)
        failed.start()
        let failureDeadline = Date().addingTimeInterval(3)
        while failed.phase == .updating && Date() < failureDeadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        check(failed.phase == .failed && failed.installedBuild == nil, "Homebrew failure cannot schedule a restart or terminate sessions")
    } catch { check(false, "Homebrew update check: \(error)") }
}
