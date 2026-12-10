import Foundation
import Darwin

/// Local, structural recognition. An unknown record retains generic highlighting;
/// address position never claims which machine is the client, server or proxy.
enum LogHighlighting {
    static let preview = #"178.251.187.9 109.164.123.18 - - [10/Dec/2026:12:19:23 +0100] "GET /wpad.dat HTTP/1.1" 404 236 "-" "Mozilla/5.0 Chrome/158.0.0.0 Googlebot/2.1""# + "\n" + #"www.example.com 192.0.2.1 - - [10/Dec/2026:12:20:01 +0100] "GET / HTTP/2.0" 200 512 "-" "curl/8.7.1""# + "\n" + #"{"status":503,"user_agent":"python-requests/2.32.0","remote_addr":"2001:db8::1"}"#
    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }
    private static let access = regex(#"^(?:\S+[ \t]+)?\S+[ \t]+\S+[ \t]+\S+[ \t]+(\[[0-9]{1,2}/[A-Za-z]{3}/[0-9]{4}:[0-9:]+[ \t]+[+-][0-9]{4}\])[ \t]+\"(GET|HEAD|POST|PUT|DELETE|CONNECT|OPTIONS|TRACE|PATCH)[ \t]+([^\"\r\n]*?)[ \t]+HTTP/[0-9.]+\"[ \t]+([1-5][0-9]{2})[ \t]+(?:[0-9]+|-)(?:[ \t]+\"(?:\\.|[^\"\\])*\"[ \t]+\"((?:\\.|[^\"\\])*)\")?(?=[ \t]|$)"#)
    private static let agentField = regex(#"(?:\"(?:http_user_agent|user_agent|userAgent|user-agent)\"[ \t]*:[ \t]*\"|\b(?:http_user_agent|user_agent|userAgent|user-agent)=\")((?:\\.|[^\"\\])*)\""#)
    private static let agentHeader = regex(#"^User-Agent:[ \t]*(.+)$"#)
    private static let products = regex(#"\b[A-Za-z][A-Za-z0-9._-]*/[A-Za-z0-9._+:-]+"#)
    private static let automated = regex(#"^(?:[A-Za-z0-9._-]*(?:bot|spider|crawler)[A-Za-z0-9._-]*|curl|wget|python-requests|python-urllib|Go-http-client|libwww-perl|facebookexternalhit|HeadlessChrome|WinHttp-Autoproxy-Service)(?:/[^\s;()\"]+)?$"#)
    private static let botNames = regex(#"\b(?:[A-Za-z0-9._-]*(?:bot|spider|crawler)[A-Za-z0-9._-]*|facebookexternalhit|HeadlessChrome|WinHttp-Autoproxy-Service)(?:/[^\s;()\"]+)?\b"#)
    private static let addresses = regex(#"(?<![\w./:])(?:(?:[0-9]{1,3}\.){3}[0-9]{1,3}|(?:[a-f0-9]{0,4}:){2,}[a-f0-9:.]*)(?![\w.:])"#)
    private static let syslogDate = regex(#"^(?:<[0-9]{1,3}>)?([A-Za-z]{3}[ \t]+[0-9]{1,2}[ \t]+[0-9]{2}:[0-9]{2}:[0-9]{2})\b"#)
    private static func isAddress(_ value: String) -> Bool {
        if value.contains(":") {
            var destination = in6_addr()
            return value.withCString { inet_pton(AF_INET6, $0, &destination) } == 1
        }
        let parts = value.split(separator: ".")
        return parts.count == 4 && parts.allSatisfy { Int($0).map { $0 <= 255 } ?? false }
    }
    struct Span { let range: NSRange; let group: HighlightGroup }
    static func spans(in text: String) -> [Span] {
        guard text.utf16.count <= 16384 else { return [] }
        let ns = text as NSString, whole = NSRange(location: 0, length: (text as NSString).length)
        var result: [Span] = []
        var agents: [NSRange] = []
        func add(_ range: NSRange, _ group: HighlightGroup) {
            if range.location != NSNotFound && range.length > 0 { result.append(Span(range: range, group: group)) }
        }
        if let match = access.firstMatch(in: text, range: whole) {
            add(match.range(at: 1), .timestamp)
            add(match.range(at: 2), .info)
            add(match.range(at: 3), .path)
            let status = Int(ns.substring(with: match.range(at: 4))) ?? 0
            add(match.range(at: 4), status >= 500 ? .error : status >= 400 ? .warning : status >= 300 || status < 200 ? .info : .success)
            let agent = match.range(at: 5)
            if agent.location != NSNotFound { agents.append(agent) }
        }
        agentField.enumerateMatches(in: text, range: whole) { match, _, stop in
            if let match { agents.append(match.range(at: 1)) }
            if agents.count >= 32 { stop.pointee = true }
        }
        if let header = agentHeader.firstMatch(in: text, range: whole) { agents.append(header.range(at: 1)) }
        for range in agents {
            // Mark the identifying product first, then the remaining agent body.
            // This also reserves browser versions against generic IP matching.
            products.enumerateMatches(in: text, range: range) { match, _, _ in
                guard let match else { return }
                let product = ns.substring(with: match.range)
                add(match.range, automated.firstMatch(in: product, range: NSRange(location: 0, length: (product as NSString).length)) == nil ? .info : .bot)
            }
            botNames.enumerateMatches(in: text, range: range) { match, _, _ in
                if let match { add(match.range, .bot) }
            }
            add(range, .agent)
        }
        if let date = syslogDate.firstMatch(in: text, range: whole) { add(date.range(at: 1), .timestamp) }
        var previous: NSRange?
        var consecutive = 0
        addresses.enumerateMatches(in: text, range: whole) { match, _, stop in
            guard let match, isAddress(ns.substring(with: match.range)),
                  !agents.contains(where: { NSIntersectionRange($0, match.range).length > 0 }) else { return }
            if let previous, match.range.location > NSMaxRange(previous),
               ns.substring(with: NSRange(location: NSMaxRange(previous), length: match.range.location - NSMaxRange(previous))).allSatisfy({ $0 == " " || $0 == "\t" || $0 == "," }) {
                consecutive += 1
            } else { consecutive = 0 }
            if consecutive % 2 == 1 { add(match.range, .secondaryAddress) }
            previous = match.range
            if result.count >= 256 { stop.pointee = true }
        }
        return Array(result.prefix(256))
    }
}
