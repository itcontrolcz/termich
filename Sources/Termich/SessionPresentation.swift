import Foundation
import Darwin

/// Information reported by terminal titles/OSC 7, for display only. It never
/// changes the saved connection, SSH arguments, credentials or history identity.
struct SessionContext {
    private(set) var identity: String?
    private(set) var host: String?
    private(set) var directory: String?
    private(set) var application: String?

    private static let applicationTitle = try! NSRegularExpression(pattern: #"^([^\s\[\]]+)\s+\[([^\[\]]+)\]\s*:\s*(.*)$"#)
    private static let shellTitle = try! NSRegularExpression(pattern: #"^([^\s@:/]+@(?:\[[^\]]+\]|[^\s:/]+))\s*:\s*(.*)$"#)
    private static let endpoint = try! NSRegularExpression(pattern: #"^(?:([^\s@/\[\]]+)@)?(\[[0-9A-Fa-f:.]+\]|[\p{L}\p{N}_.:-]+)$"#)

    private static func clean(_ value: String) -> String {
        String(value.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(4096)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private static func captures(_ regex: NSRegularExpression, _ value: String) -> [String]? {
        let string = value as NSString
        guard let match = regex.firstMatch(in: value, range: NSRange(location: 0, length: string.length)) else { return nil }
        return (1..<match.numberOfRanges).map { index in
            let range = match.range(at: index)
            return range.location == NSNotFound ? "" : string.substring(with: range)
        }
    }
    private mutating func setEndpoint(_ value: String) -> Bool {
        guard let parts = Self.captures(Self.endpoint, value), !parts[1].isEmpty else { return false }
        let hostname = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host?.lowercased() != hostname.lowercased() { directory = nil; application = nil }
        identity = value
        host = hostname
        return true
    }
    mutating func updateForegroundSSH(_ target: String) {
        identity = Self.clean(target); host = identity
        directory = nil; application = nil
    }
    // Only a complete, idle user@host shell prompt is accepted. Output, typed
    // SSH commands, authentication questions and full-screen programs cannot
    // establish a new endpoint. No shell command or network lookup is needed.
    private static let prompt = try! NSRegularExpression(pattern: #"^(?:\[([^\s@\[\]]+@[^\s:/\[\]]+)(?::|\s+)([^\]\r\n]*)\]|([^\s@:\[\]]+@[^\s:/\[\]]+)(?::|\s+)([^#$%❯>\r\n]*))\s*[#$%❯>]\s+$"#)
    mutating func updatePrompt(_ raw: String) {
        guard raw.utf8.count < 4096, let parts = Self.captures(Self.prompt, raw) else { return }
        let endpoint = parts[0].isEmpty ? parts[2] : parts[0]
        let path = (parts[0].isEmpty ? parts[3] : parts[1]).trimmingCharacters(in: .whitespaces)
        guard path == "~" || path.hasPrefix("~/") || path.hasPrefix("/"), setEndpoint(endpoint) else { return }
        directory = path
        application = nil
    }
    mutating func updateTitle(_ raw: String) {
        let title = Self.clean(raw)
        if let parts = Self.captures(Self.applicationTitle, title), setEndpoint(parts[1]) {
            application = parts[0]
            directory = parts[2].isEmpty ? nil : parts[2]
        } else if let parts = Self.captures(Self.shellTitle, title), setEndpoint(parts[0]) {
            application = nil
            directory = parts[1].isEmpty ? nil : parts[1]
        } else if title.hasPrefix("/") || title == "~" || title.hasPrefix("~/") {
            directory = title
            application = nil
        } else {
            // Programs may replace the title with only their name. Keep the
            // last reported endpoint until a subsequent host report changes it.
            application = title.isEmpty ? nil : title
        }
    }
    mutating func updateDirectory(_ raw: String) {
        let value = Self.clean(raw)
        if let url = URL(string: value), url.scheme?.lowercased() == "file" {
            if let hostname = url.host, !hostname.isEmpty {
                if host?.lowercased() != hostname.lowercased() { _ = setEndpoint(hostname) }
            }
            if url.path.hasPrefix("/") { directory = url.path }
        } else if value.hasPrefix("/") { directory = value }
    }
    // Read the kernel hostname directly. Foundation host resolution can involve
    // name-service traffic; display labels must not browse the local network.
    static let localHostName: String = {
        var name = [CChar](repeating: 0, count: 1024)
        let result = name.withUnsafeMutableBufferPointer { gethostname($0.baseAddress!, $0.count) }
        guard result == 0 else { return "" }
        name[name.count - 1] = 0
        return String(cString: name)
    }()
    static func isLocalHost(_ value: String) -> Bool {
        let host = value.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".[]"))
        if ["localhost", "127.0.0.1", "::1"].contains(host) { return true }
        let local = localHostName.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !local.isEmpty else { return false }
        let short = local.split(separator: ".").first.map(String.init) ?? local
        return ["localhost", "127.0.0.1", "::1", local, short, short + ".local"].contains(host)
    }
    var reportsRemoteHost: Bool { host.map { !Self.isLocalHost($0) } ?? false }
}

extension Session {
    var displayName: String { context.identity ?? connection.label }
    // Keep the full login identity in headers/tooltips, but spend the narrow
    // sidebar's space on the server name instead of the username.
    var sidebarName: String {
        let name = displayName
        guard context.identity != nil || effectiveConnection.kind == "ssh" else { return name }
        if let url = URLComponents(string: name), url.scheme?.lowercased() == "ssh", let host = url.host {
            return host + (url.port.map { ":" + String($0) } ?? "")
        }
        if let at = name.lastIndex(of: "@"), name.index(after: at) < name.endIndex {
            return String(name[name.index(after: at)...])
        }
        return name
    }
    var displayDetail: String {
        let parts = [context.directory, context.application].compactMap { $0 }.filter { !$0.isEmpty && $0 != displayName }
        return parts.isEmpty ? effectiveConnection.detail : parts.joined(separator: " · ")
    }
    var displaySummary: String {
        var lines = [displayName, displayDetail]
        if !lines.contains(connection.detail) { lines.append(connection.detail) }
        return lines.joined(separator: "\n")
    }
}
