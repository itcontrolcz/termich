import Foundation
import Darwin

/// Discover files only; never execute Match exec, ProxyCommand or connect to a host.
enum SSHConfiguration {
    struct File: Identifiable { let url: URL; let text: String; var id: String { url.path } }
    static func words(_ line: String) -> [String] {
        var result: [String] = [], word = "", quote: Character?, escaped = false
        for c in line {
            if escaped { word.append(c); escaped = false; continue }
            if c == "\\" { escaped = true; continue }
            if let q = quote { if c == q { quote = nil } else { word.append(c) }; continue }
            if c == "\"" || c == "'" { quote = c; continue }
            if c == "#" { break }
            if c.isWhitespace || (c == "=" && (result.isEmpty || (result.count == 1 && word.isEmpty))) {
                if !word.isEmpty { result.append(word); word = "" }
            } else { word.append(c) }
        }
        if escaped { word.append("\\") }
        if !word.isEmpty { result.append(word) }
        return result
    }
    static func files(root: URL, warnings: inout [String]) -> [File] {
        var result: [File] = [], visited = Set<String>()
        let base = root.deletingLastPathComponent()
        func read(_ original: URL, depth: Int) {
            let url = original.standardizedFileURL.resolvingSymlinksInPath()
            guard !visited.contains(url.path) else { return }
            guard depth <= 16, visited.count < 512 else { warnings.append(tr("Příliš mnoho vnořených SSH konfigurací.")); return }
            visited.insert(url.path)
            let exists = FileManager.default.fileExists(atPath: url.path)
            let text: String
            do { text = exists ? try String(contentsOf: url, encoding: .utf8) : "" }
            catch { warnings.append(url.path + ": " + error.localizedDescription); return }
            result.append(File(url: url, text: text))
            for line in text.components(separatedBy: .newlines) {
                let parts = words(line)
                guard parts.first?.lowercased() == "include" else { continue }
                for raw in parts.dropFirst() {
                    var pattern = raw.replacingOccurrences(of: "%d", with: FileManager.default.homeDirectoryForCurrentUser.path).replacingOccurrences(of: "%u", with: NSUserName()).replacingOccurrences(of: "%%", with: "%")
                    if let regex = try? NSRegularExpression(pattern: #"\$\{([^}]+)\}"#) {
                        for match in regex.matches(in: pattern, range: NSRange(pattern.startIndex..., in: pattern)).reversed() {
                            if let range = Range(match.range(at: 1), in: pattern), let full = Range(match.range, in: pattern), let value = ProcessInfo.processInfo.environment[String(pattern[range])] { pattern.replaceSubrange(full, with: value) }
                        }
                    }
                    if pattern.contains("%") || pattern.contains("${") { warnings.append(tr("Include závislý na cílovém serveru otevřete ručně:") + " " + raw); continue }
                    pattern = (pattern as NSString).expandingTildeInPath
                    if !pattern.hasPrefix("/") { pattern = base.appendingPathComponent(pattern).path }
                    var matches = glob_t()
                    let status = pattern.withCString { Darwin.glob($0, 0, nil, &matches) }
                    if status == 0, let paths = matches.gl_pathv {
                        for index in 0..<Int(matches.gl_pathc) { if let path = paths[index] { read(URL(fileURLWithPath: String(cString: path)), depth: depth + 1) } }
                    } else if !pattern.contains(where: { "*?[".contains($0) }) {
                        read(URL(fileURLWithPath: pattern), depth: depth + 1)
                    }
                    globfree(&matches)
                }
            }
        }
        read(root, depth: 0)
        return result
    }
    static func save(_ text: String, file: File) throws {
        let current = FileManager.default.fileExists(atPath: file.url.path) ? try String(contentsOf: file.url, encoding: .utf8) : ""
        guard current == file.text else { throw NSError(domain: "TermichSSH", code: 1, userInfo: [NSLocalizedDescriptionKey: tr("Soubor byl změněn jiným programem. Načtěte jej znovu před uložením.")]) }
        let directory = file.url.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) }
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.url.path)
        let temporary = directory.appendingPathComponent(".termich-ssh-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard FileManager.default.createFile(atPath: temporary.path, contents: Data(text.utf8), attributes: [.posixPermissions: attributes?[.posixPermissions] ?? 0o600]) else { throw CocoaError(.fileWriteUnknown) }
        guard rename(temporary.path, file.url.path) == 0 else { throw CocoaError(.fileWriteNoPermission) }
    }
}
