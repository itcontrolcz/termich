import Foundation

func checkHomebrewNotice(check: (Bool, String) -> Void) {
    let sha = String(repeating: "a", count: 40)
    let formula = "class Termich < Formula\n  url \"https://github.com/itcontrolcz/termich/archive/\(sha).tar.gz\"\n  version \"0.17.7\"\nend\n"
    let source = HomebrewUpdateSource.parse(Data(formula.utf8))
    check(source?.version == "0.17.7" && source?.reference == sha
          && source?.infoURL.absoluteString == "https://raw.githubusercontent.com/itcontrolcz/termich/\(sha)/Info.plist", "Homebrew notification follows the formula's pinned GitHub source revision")
    let tag = formula.replacingOccurrences(of: sha, with: "refs/tags/v0.17.7")
    check(HomebrewUpdateSource.parse(Data(tag.utf8))?.reference == "v0.17.7", "Homebrew notification also accepts immutable release tags")
    check(HomebrewUpdateSource.parse(Data(formula.replacingOccurrences(of: "github.com", with: "untrusted.example").utf8)) == nil
          && HomebrewUpdateSource.parse(Data(formula.replacingOccurrences(of: "https:", with: "http:").utf8)) == nil
          && HomebrewUpdateSource.parse(Data(tag.replacingOccurrences(of: "refs/tags/v0.17.7", with: "refs/tags/v0.17.6").utf8)) == nil,
          "Update metadata rejects other repositories, insecure URLs and mismatched tags")
    func info(version: String = "0.17.7", build: String = "52", identifier: String = "cz.itcontrol.termich", minimum: String = "13.0") -> Data {
        try! PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": identifier, "CFBundleVersion": build, "CFBundleShortVersionString": version, "LSMinimumSystemVersion": minimum], format: .xml, options: 0)
    }
    let candidate = source?.notice(from: info(), systemVersion: "14.0", notes: "Source release notes")
    check(candidate?.version == "0.17.7" && candidate?.build == "52" && candidate?.notes == "Source release notes",
          "Homebrew source updates need no downloadable ZIP or Sparkle archive signature to be announced")
    check(source?.notice(from: info(version: "0.17.8"), systemVersion: "14.0") == nil
          && source?.notice(from: info(build: "invalid"), systemVersion: "14.0") == nil
          && source?.notice(from: info(identifier: "another.application"), systemVersion: "14.0") == nil
          && source?.notice(from: info(minimum: "99.0"), systemVersion: "14.0") == nil,
          "Homebrew source version, application identity, numeric build and OS compatibility are validated")
    check(source?.notesURL(language: "cs").path.hasSuffix("/cs.md") == true
          && source?.notesURL(language: "../../unexpected").path.hasSuffix("/en.md") == true,
          "Source release notes use a fixed localized repository path")
    let suite = "TermichHomebrewNotice." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let old = AppUpdates(preferences: preferences, installedBuild: "50")
    if let candidate { old.remember(candidate) }
    old.remember(.init(build: "49", version: "0.17.4", notes: nil))
    check(old.newVersion == "0.17.7", "An older ZIP channel cannot replace a newer Homebrew update notice")
    let current = AppUpdates(preferences: preferences, installedBuild: "52")
    check(current.newVersion == nil, "The current Homebrew build shows no available-update badge")
}
