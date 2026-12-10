import Foundation
import Sparkle

/// Read-only metadata from the same immutable source revision used by Homebrew.
/// No Ruby is evaluated and no brew command is run during notification checks.
struct HomebrewUpdateSource: Equatable {
    static let formulaURL = URL(string: "https://raw.githubusercontent.com/itcontrolcz/termich/main/Formula/termich.rb")!
    let version: String
    let reference: String
    var infoURL: URL { URL(string: "https://raw.githubusercontent.com/itcontrolcz/termich/\(reference)/Info.plist")! }
    func notesURL(language: String) -> URL {
        URL(string: "https://raw.githubusercontent.com/itcontrolcz/termich/\(reference)/Resources/ReleaseNotes/\(language == "cs" ? "cs" : "en").md")!
    }
    static func parse(_ data: Data) -> Self? {
        guard data.count <= 100_000, let text = String(data: data, encoding: .utf8) else { return nil }
        func capture(_ pattern: String) -> String? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[range])
        }
        guard let version = capture(#"^\s*version\s+"([0-9]+\.[0-9]+\.[0-9]+)"\s*$"#),
              let reference = capture(#"^\s*url\s+"https://github\.com/itcontrolcz/termich/archive/(?:refs/tags/)?([a-f0-9]{40}|v[0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz"\s*$"#),
              reference.count == 40 || reference == "v" + version else { return nil }
        return Self(version: version, reference: reference)
    }
    func notice(from data: Data, systemVersion: String, notes: String? = nil) -> UpdateNotice? {
        guard data.count <= 100_000,
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == "cz.itcontrol.termich",
              info["CFBundleShortVersionString"] as? String == version,
              let build = info["CFBundleVersion"] as? String, !build.isEmpty, build.count <= 20,
              build.allSatisfy(\.isNumber) else { return nil }
        if let minimum = info["LSMinimumSystemVersion"] as? String,
           SUStandardVersionComparator.default.compareVersion(minimum, toVersion: systemVersion) == .orderedDescending { return nil }
        return UpdateNotice(build: build, version: version, notes: notes)
    }
}
