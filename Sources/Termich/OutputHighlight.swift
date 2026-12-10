import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

enum HighlightGroup: String, Codable, CaseIterable, Identifiable {
    case error, warning, success, info, debug, network, secondaryAddress, agent, bot, domain, path, directory, executable, link, file, permissions, owner, size, timestamp
    var id: String { rawValue }
    var label: String {
        switch self {
        case .error: return "Chyby"
        case .warning: return "Varování"
        case .success: return "Úspěšné stavy"
        case .info: return "Informace"
        case .debug: return "Ladicí zprávy"
        case .network: return "IP a MAC adresy"
        case .secondaryAddress: return "Sousední IP adresy"
        case .agent: return "User-Agent"
        case .bot: return "Boti a automatizovaní klienti"
        case .domain: return "Domény a subdomény"
        case .path: return "Cesty a URL"
        case .directory: return "Složky"
        case .executable: return "Spustitelné soubory"
        case .link: return "Symbolické odkazy"
        case .file: return "Běžné soubory"
        case .permissions: return "Oprávnění"
        case .owner: return "Vlastník a skupina"
        case .size: return "Velikosti"
        case .timestamp: return "Datum a čas"
        }
    }
    var paletteIndex: Int {
        switch self {
        case .error: return 1
        case .warning, .permissions, .bot: return 3
        case .success, .executable: return 2
        case .info, .directory: return 4
        case .debug, .network: return 5
        case .path, .link, .owner, .domain, .secondaryAddress: return 6
        case .agent: return 7
        case .size: return 3
        case .timestamp: return 8
        case .file: return 7
        }
    }
}
struct CustomHighlightRule: Codable, Equatable, Identifiable {
    var id = UUID()
    var text = ""
    var color: UInt32 = 0x5C9DFF
    var enabled = true
}
struct HighlightSettings: Codable, Equatable {
    var enabled = true
    var disabledGroups: Set<HighlightGroup> = []
    var colors: [String: UInt32] = [:]
    var customRules: [CustomHighlightRule] = []
    var logFormattingEnabled: Bool? = nil
}
struct OutputHighlightSpan: Equatable {
    let range: NSRange
    let color: UInt32
    let group: HighlightGroup?
}

// Own, bounded matching rules. No terminal input, shell integration, network
// requests or changes to the emulated buffer are needed for highlighting.
final class OutputHighlighter {
    private var theme: TerminalTheme
    private var cache: [String: [OutputHighlightSpan]] = [:]
    private var order: [String] = []
    private(set) var analysisCount = 0
    init(theme: TerminalTheme) { self.theme = theme }
    func configure(_ theme: TerminalTheme) {
        self.theme = theme
        cache.removeAll(keepingCapacity: true)
        order.removeAll(keepingCapacity: true)
    }
    static func color(_ group: HighlightGroup, in theme: TerminalTheme) -> UInt32 {
        if let custom = theme.highlighting?.colors[group.rawValue] { return custom }
        if group == .agent || group == .timestamp {
            // Muted text follows the foreground/background contrast, rather
            // than ANSI dark gray which can vanish on a dark profile.
            let weight: UInt32 = group == .agent ? 8 : 7
            var result: UInt32 = 0
            for shift in [0, 8, 16] {
                let foreground = (theme.foreground >> shift) & 255, background = (theme.background >> shift) & 255
                result |= ((foreground * weight + background * (10 - weight)) / 10) << shift
            }
            return result
        }
        return group == .file && theme.light ? theme.foreground : theme.ansi[group.paletteIndex]
    }
    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }
    private static let levels: [(HighlightGroup, NSRegularExpression)] = [
        (.error, regex(#"\b(?:error\d?|fatal|failed|failure|panic|denied)\b"#)),
        (.warning, regex(#"\b(?:warn(?:ing)?\d?|deprecated)\b"#)),
        (.success, regex(#"\b(?:ok|yes|success(?:ful)?|passed)\b"#)),
        (.info, regex(#"\binfo\d?\b"#)), (.debug, regex(#"\b(?:debug\d?|trace)\b"#))
    ]
    private static let urls = regex(#"\b(?:https?|ssh|sftp|ftp)://[^\s<>\"']+"#)
    // A slash inside encoded data is not a token boundary. Stop before prompt
    // separators so a missing newline cannot swallow user@host or the next prompt.
    private static let paths = regex(#"(?<![^\s\"'=(\[{,:;])(?:~?/|\.{1,2}/)[^\s<>\"'`|&;(){}\[\],:@#$%]+"#)
    private static func plausiblePath(_ value: String) -> Bool {
        let component = value.dropFirst()
        guard value.hasPrefix("/"), !component.contains("/"), component.count >= 16 else { return true }
        // Wrapped Base64/key fragments can start with '/'. Treat opaque single
        // components conservatively; real nested paths and named files still work.
        guard component.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "+=".contains($0)) }) else { return true }
        let upper = component.filter { $0.isUppercase }.count
        let lower = component.filter { $0.isLowercase }.count
        return !component.contains("+") && !component.contains("=") && !(upper >= 4 && lower >= 4)
    }
    private static let domains = regex(#"(?<![\p{L}\p{N}_.-])(?:[\p{L}\p{N}](?:[\p{L}\p{M}\p{N}-]{0,61}[\p{L}\p{N}])?\.)+[\p{L}](?:[\p{L}\p{M}\p{N}-]{0,61}[\p{L}\p{N}])?(?![\p{L}\p{N}_-]|\.[\p{L}\p{N}-])"#)
    private static func plausibleDomain(_ value: String) -> Bool {
        guard value.utf8.count <= 253 else { return false }
        let labels = value.lowercased().split(separator: ".")
        guard labels.count >= 2, let last = labels.last else { return false }
        let suffix = String(last)
        // These are also TLDs, but standalone two-label names are common files.
        if labels.count == 2, ["sh", "py", "pl", "rs", "md", "java", "zip", "mov"].contains(suffix), labels.first != "www" { return false }
        if DomainSuffixes.values.contains(suffix) { return true }
        // IDNA conversion is local URL parsing; it never resolves or contacts a host.
        guard let host = URL(string: "https://" + value)?.host,
              let asciiSuffix = host.lowercased().split(separator: ".").last else { return false }
        return DomainSuffixes.values.contains(String(asciiSuffix))
    }
    private static let httpStatuses = [
        regex(#"\bHTTP/[0-9]+(?:\.[0-9]+)?[\"']?[ \t]+([1-5][0-9]{2})(?![0-9])"#),
        regex(#"[\"](?:GET|HEAD|POST|PUT|DELETE|CONNECT|OPTIONS|TRACE|PATCH)[ \t]+[^\"\r\n]*[\"][ \t]+([1-5][0-9]{2})(?![0-9])"#),
        regex(#"\b(?:http[._-])?(?:status(?:[._-]?code)?|response[._-]status)[\"']?[ \t]*[:=][ \t]*[\"']?([1-5][0-9]{2})(?![0-9])"#)
    ]
    private static let ipv4 = regex(#"(?<![\w./])(?:\d{1,3}\.){3}\d{1,3}(?![\w.])"#)
    private static let ipv6 = regex(#"(?<![\w:])(?:[a-f0-9]{0,4}:){2,}[a-f0-9:.]*(?![\w:])"#)
    private static let mac = regex(#"(?<![\w])(?:(?:[a-f0-9]{2}:){5}[a-f0-9]{2}|(?:[a-f0-9]{2}-){5}[a-f0-9]{2}|(?:[a-f0-9]{4}\.){2}[a-f0-9]{4})(?![\w])"#)
    private static let time = regex(#"(?<!\d)(?:\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)?|\d{2}:\d{2}:\d{2}(?:\.\d+)?)(?!\d)"#)
    // BSD/GNU long listing: capture metadata and the complete filename, including spaces.
    private static let listing = regex(#"^([bcdlps-][rwxstST-]{9}[+@.]?)\s+\d+\s+(\S+)\s+(\S+)\s+(\d+(?:[.,]\d+)?[KMGTPE]?|\d+,\s*\d+)\s+((?:\S+\s+\d{1,2}\s+[\d:]+|\d{4}-\d{2}-\d{2}\s+[\d:]+(?:\s+[+-]\d{4})?))\s+(.+?)\s*$"#)
    func spans(in text: String) -> [OutputHighlightSpan] {
        let settings = theme.highlighting ?? HighlightSettings()
        guard settings.enabled, text.utf16.count <= 16384 else { return [] }
        if let result = cache[text] { return result }
        analysisCount += 1
        let ns = text as NSString
        let whole = NSRange(location: 0, length: ns.length)
        var spans: [OutputHighlightSpan] = []
        var occupied = IndexSet()
        func add(_ range: NSRange, _ group: HighlightGroup?, color: UInt32? = nil) {
            guard range.length > 0, range.location != NSNotFound, NSMaxRange(range) <= ns.length, spans.count < 256 else { return }
            if let group, settings.disabledGroups.contains(group) { return }
            var free = IndexSet(integersIn: range.location..<NSMaxRange(range))
            free.subtract(occupied)
            for run in free.rangeView {
                if spans.count >= 256 { break }
                spans.append(OutputHighlightSpan(range: NSRange(location: run.lowerBound, length: run.count), color: color ?? group.map { Self.color($0, in: theme) } ?? theme.foreground, group: group))
                occupied.insert(integersIn: run)
            }
        }
        // User literal rules have priority. There is deliberately no unbounded user regex.
        for rule in settings.customRules.prefix(32) where rule.enabled && !rule.text.isEmpty && rule.text.utf16.count <= 128 {
            var remaining = whole
            while remaining.length > 0 && spans.count < 256 {
                let found = ns.range(of: rule.text, options: [.caseInsensitive, .literal], range: remaining)
                if found.location == NSNotFound { break }
                add(found, nil, color: rule.color)
                remaining = NSRange(location: NSMaxRange(found), length: ns.length - NSMaxRange(found))
            }
        }
        if settings.logFormattingEnabled != false {
            for span in LogHighlighting.spans(in: text) { add(span.range, span.group) }
        }
        if let match = Self.listing.firstMatch(in: text, range: whole) {
            add(match.range(at: 1), .permissions)
            add(match.range(at: 2), .owner); add(match.range(at: 3), .owner)
            add(match.range(at: 4), .size); add(match.range(at: 5), .timestamp)
            let mode = ns.substring(with: match.range(at: 1))
            let name = match.range(at: 6)
            if mode.first == "d" { add(name, .directory) }
            else if mode.first == "l" {
                let arrow = ns.range(of: " -> ", range: name)
                add(arrow.location == NSNotFound ? name : NSRange(location: name.location, length: arrow.location - name.location), .link)
                if arrow.location != NSNotFound { add(NSRange(location: NSMaxRange(arrow), length: NSMaxRange(name) - NSMaxRange(arrow)), .path) }
            } else { add(name, mode.dropFirst().contains(where: { "xst".contains($0) }) ? .executable : .file) }
        }
        func match(_ regex: NSRegularExpression, _ group: HighlightGroup, valid: @escaping (String) -> Bool = { _ in true }) {
            guard !settings.disabledGroups.contains(group) else { return }
            regex.enumerateMatches(in: text, range: whole) { result, _, stop in
                guard let result else { return }
                if valid(ns.substring(with: result.range)) { add(result.range, group) }
                if spans.count >= 256 { stop.pointee = true }
            }
        }
        match(Self.urls, .path)
        match(Self.mac, .network)
        match(Self.ipv4, .network) { address in address.split(separator: ".").allSatisfy { Int($0).map { $0 <= 255 } ?? false } }
        match(Self.ipv6, .network) { address in
            var value = in6_addr()
            return address.withCString { inet_pton(AF_INET6, $0, &value) } == 1
        }
        match(Self.paths, .path, valid: Self.plausiblePath)
        match(Self.domains, .domain, valid: Self.plausibleDomain)
        for regex in Self.httpStatuses {
            regex.enumerateMatches(in: text, range: whole) { result, _, stop in
                guard let result, result.numberOfRanges > 1 else { return }
                let range = result.range(at: 1)
                let code = Int(ns.substring(with: range)) ?? 0
                let group: HighlightGroup = code >= 500 ? .error : (code >= 400 ? .warning : (code >= 300 || code < 200 ? .info : .success))
                add(range, group)
                if spans.count >= 256 { stop.pointee = true }
            }
        }
        for (group, rule) in Self.levels { match(rule, group) }
        match(Self.time, .timestamp)
        if order.count >= 256 { cache.removeValue(forKey: order.removeFirst()) }
        order.append(text); cache[text] = spans
        return spans
    }
    static let preview = "[INFO] Connected to 192.168.1.10\nwww.example.com HTTP/2 200 · HTTP/1.1 403\n[OK] success · [WARNING] retry · [ERROR] failed\n[DEBUG] 2026-12-06 12:35:10 MAC aa:bb:cc:dd:ee:ff\ndrwxr-xr-x  3 me staff 512 Dec  6 12:35 Documents\n-rwxr-xr-x  1 me staff 128 Dec  6 12:35 start.sh\nlrwxr-xr-x  1 me staff  11 Dec  6 12:35 current -> /srv/app\n-rw-r--r--  1 me staff 256 Dec  6 12:35 config.ini"
}
