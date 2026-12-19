import AppKit

/// Repairs only Termich tiles; all other Dock entries and their order survive.
enum LauncherLinks {
    // The final .app path must be a bundle, not a symlink: Dock treats a
    // symlink as a separate alias tile instead of the running application.
    static func launcher(application: URL, homebrewPrefix: String?) -> URL {
        guard let prefix = homebrewPrefix, ["/opt/homebrew", "/usr/local"].contains(prefix) else { return application }
        return URL(fileURLWithPath: prefix + "/opt/termich/Termich.app", isDirectory: true)
    }
    static func tiles(_ input: [[String: Any]], canonical: URL, recent: Bool, pinIfMissing: Bool = false) -> [[String: Any]] {
        var found = false
        var result = input.compactMap { tile -> [String: Any]? in
            guard var data = tile["tile-data"] as? [String: Any],
                  data["bundle-identifier"] as? String == SingleInstance.identifier else { return tile }
            if recent || found { return nil }
            found = true
            var result = tile
            data["file-data"] = ["_CFURLString": canonical.absoluteString, "_CFURLStringType": 15]
            data["file-label"] = "Termich"
            data["file-type"] = 41
            // Dock bookmarks resolve the old Cellar inode even after opt changes.
            data.removeValue(forKey: "book")
            result["tile-data"] = data
            return result
        }
        if pinIfMissing && !recent && !found {
            result.append(["GUID": Int(UInt32.random(in: 1...UInt32.max)), "tile-type": "file-tile", "tile-data": ["bundle-identifier": SingleInstance.identifier, "file-label": "Termich", "file-type": 41, "file-data": ["_CFURLString": canonical.absoluteString, "_CFURLStringType": 15]]])
        }
        return result
    }
    static func repair(pinIfMissing: Bool = false) {
        let application = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Termich.app", isDirectory: true)
        guard let bundle = Bundle(url: application), bundle.bundleIdentifier == SingleInstance.identifier else { return }
        let canonical = launcher(application: application, homebrewPrefix: bundle.object(forInfoDictionaryKey: "TermichHomebrewPrefix") as? String)
        guard Bundle(url: canonical)?.bundleIdentifier == SingleInstance.identifier else { return }
        let current = canonical.resolvingSymlinksInPath()
        let running = Set(NSRunningApplication.runningApplications(withBundleIdentifier: SingleInstance.identifier).compactMap { $0.bundleURL?.resolvingSymlinksInPath() })
        for url in NSWorkspace.shared.urlsForApplications(withBundleIdentifier: SingleInstance.identifier) {
            let old = url.resolvingSymlinksInPath()
            guard old != current, !running.contains(old),
                  ["/opt/homebrew/Cellar/termich/", "/usr/local/Cellar/termich/"].contains(where: { old.path.hasPrefix($0) }),
                  Bundle(url: old)?.bundleIdentifier == SingleInstance.identifier,
                  SingleInstance.build(old) < SingleInstance.build(current) else { continue }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister")
            process.arguments = ["-u", old.path]
            do { try process.run(); process.waitUntilExit() } catch { continue }
        }
        let domain = "com.apple.dock" as CFString
        var changed = false
        for key in ["persistent-apps", "recent-apps"] {
            guard let before = CFPreferencesCopyAppValue(key as CFString, domain) as? [[String: Any]] else { continue }
            let after = tiles(before, canonical: canonical, recent: key == "recent-apps", pinIfMissing: pinIfMissing)
            if !(before as NSArray).isEqual(to: after) {
                CFPreferencesSetAppValue(key as CFString, after as CFArray, domain)
                changed = true
            }
        }
        if changed, CFPreferencesAppSynchronize(domain) {
            let process = Process(); process.executableURL = URL(fileURLWithPath: "/usr/bin/killall"); process.arguments = ["Dock"]
            do { try process.run(); process.waitUntilExit() } catch { return }
        }
    }
}
