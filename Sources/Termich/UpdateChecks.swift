import Foundation
import AppKit
import Sparkle

func checkUpdateConfiguration(check: (Bool, String) -> Void) {
    let feedURL = URL(string: "https://raw.githubusercontent.com/itcontrolcz/termich/main/appcast.xml?existing=1")!
    let firstRequest = AppUpdates.noticeRequest(url: feedURL)
    let secondRequest = AppUpdates.noticeRequest(url: feedURL)
    check(firstRequest.url != secondRequest.url && firstRequest.url?.query?.contains("existing=1") == true
          && firstRequest.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData
          && firstRequest.value(forHTTPHeaderField: "Cache-Control")?.contains("no-store") == true,
          "Update notice checks bypass local and CDN caches while retaining feed parameters")
    check(AppUpdates.noticeInterval == 300, "Update badge uses the five-minute background check interval")
    let key = Data(repeating: 1, count: 32).base64EncodedString()
    check(AppUpdates.validConfiguration(["SUFeedURL": "https://updates.example.test/appcast.xml", "SUPublicEDKey": key]),
          "Updater accepts an HTTPS feed and a complete Ed25519 public key")
    check(!AppUpdates.validConfiguration([:])
          && !AppUpdates.validConfiguration(["SUFeedURL": "http://updates.example.test/feed", "SUPublicEDKey": key])
          && !AppUpdates.validConfiguration(["SUFeedURL": "https://user:password@updates.example.test/feed", "SUPublicEDKey": key])
          && !AppUpdates.validConfiguration(["SUFeedURL": "https://updates.example.test/feed", "SUPublicEDKey": "invalid"]),
          "Updater stays disabled for missing configuration, insecure feeds, embedded credentials and invalid keys")
    let signature = Data(repeating: 2, count: 64).base64EncodedString()
    func feed(_ minimum: String = "13.0") -> Data {
        Data("""
        <rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel><item><sparkle:version>31</sparkle:version><sparkle:shortVersionString>0.12.1</sparkle:shortVersionString><sparkle:minimumSystemVersion>\(minimum)</sparkle:minimumSystemVersion><description>Notes</description><enclosure url="https://github.com/itcontrolcz/termich/releases/download/v0.12.1/app.zip" sparkle:edSignature="\(signature)"/></item></channel></rss>
        """.utf8)
    }
    let notice = UpdateNoticeParser.latest(in: feed(), systemVersion: "14.0", arm64: true)
    check(notice?.build == "31" && notice?.version == "0.12.1" && notice?.notes == "Notes",
          "Toolbar update notice reads version and notes from the public appcast format")
    check(UpdateNoticeParser.latest(in: feed("99.0"), systemVersion: "14.0", arm64: true) == nil
        && UpdateNoticeParser.latest(in: Data("broken XML".utf8), systemVersion: "14.0", arm64: true) == nil,
        "Incompatible systems and malformed metadata cannot create an update badge")
    let suite = "TermichUpdateNotice." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let updates = AppUpdates(preferences: preferences, installedBuild: "30")
    if let notice { updates.remember(notice) }
    updates.standardUserDriverWillFinishUpdateSession()
    check(updates.newVersion == "0.12.1", "Dismissing the updater dialog keeps the available-version reminder")
    let reopened = AppUpdates(preferences: preferences, installedBuild: "30")
    check(reopened.newVersion == "0.12.1", "Available update badge persists across application launches")
    let installed = AppUpdates(preferences: preferences, installedBuild: "31")
    check(installed.newVersion == nil, "Installing the announced build clears the cached update badge")

}

func checkUpdateWorkspace(in directory: URL, check: (Bool, String) -> Void) {
    let suite = "TermichUpdateChecks." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let location = directory.appendingPathComponent("update-checks/connections.json")
    let store = Store(historyLocation: location, startInitial: false, preferences: preferences)
    store.open(Connection(kind: "shell", target: "/bin/sh"))
    store.open(Connection(kind: "ssh", target: "demo.example.test"))
    store.open(Connection(kind: "ssh", target: "demo.example.test"))
    store.open(Connection(kind: "shell", target: "/bin/zsh"))
    store.setPaneCount(4)
    store.focus(store.visibleIDs[2])
    store.linkedScrollIDs = Set(store.visibleIDs.prefix(3))
    store.sessions[0].workingDirectory = directory.path
    do {
        try store.saveUpdateWorkspace(source: "27", target: "28")
        let data = try Data(contentsOf: store.updateWorkspaceURL)
        check(!String(decoding: data, as: UTF8.self).contains("terminal"), "Update workspace stores connection identities, not screen contents or commands")
        let mode = try FileManager.default.attributesOfItem(atPath: store.updateWorkspaceURL.path)[.posixPermissions] as? Int
        check(mode == 0o600, "Update workspace is readable only by the current user")
        let restored = Store(historyLocation: location, startInitial: false, preferences: preferences)
        check(restored.restoreUpdateWorkspace(build: "28") && restored.sessions.map(\.connection) == store.sessions.map(\.connection), "Update restoration preserves duplicate SSH sessions and shell order")
        check(restored.visibleIDs.compactMap { id in restored.sessions.firstIndex { $0.id == id } } == store.visibleIDs.compactMap { id in store.sessions.firstIndex { $0.id == id } }
            && restored.activeID == restored.visibleIDs[2] && restored.linkedScrollIDs == Set(restored.visibleIDs.prefix(3)), "Update restoration preserves four-pane layout, focus and linked scrolling")
        check(restored.sessions[0].workingDirectory == directory.path && !restored.restoreUpdateWorkspace(build: "28"), "Local directory is restored and the workspace is consumed once")
        try store.saveUpdateWorkspace(source: "27", target: "28")
        let stale = Store(historyLocation: location, startInitial: false, preferences: preferences)
        check(!stale.restoreUpdateWorkspace(build: "27") && stale.sessions.isEmpty, "Cancelled or unrelated updates cannot reopen stale connections")
        let invalid = UpdateWorkspace(sourceBuild: "27", targetBuild: "28", entries: [.init(connection: Connection(kind: "shell", target: "/bin/sh"), directory: nil)], panes: [0, 5], focus: 0, linked: [])
        check(!invalid.valid(for: "28"), "Malformed workspace indexes are rejected before restoration")
        let comparator = SUStandardVersionComparator.default
        check(comparator.compareVersion("28", toVersion: "27") == .orderedDescending && comparator.compareVersion("28", toVersion: "28") == .orderedSame, "Sparkle compares numeric build numbers without re-offering the installed build")
        check(AppUpdates.shared.responds(to: NSSelectorFromString("updater:willInstallUpdate:"))
            && AppUpdates.shared.responds(to: NSSelectorFromString("updater:didFinishUpdateCycleForUpdateCheck:error:"))
            && AppUpdates.shared.responds(to: NSSelectorFromString("standardUserDriverShowVersionHistoryForAppcastItem:")), "Sparkle restart, completion and release-notes callbacks are wired to their actual selectors")
    } catch { check(false, "Update workspace check: \(error)") }
}
