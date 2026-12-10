import Foundation
import AppKit

func checkLogHighlighting(check: (Bool, String) -> Void) {
    var theme = ThemeCatalog.all.first { $0.id == "nord" }!
    let engine = OutputHighlighter(theme: theme)
    func tokens(_ text: String, _ group: HighlightGroup) -> [String] {
        engine.spans(in: text).filter { $0.group == group }.map { (text as NSString).substring(with: $0.range) }
    }
    let log = #"178.251.187.9 109.164.123.18 - - [10/Dec/2026:12:19:23 +0100] "GET /wpad.dat HTTP/1.1" 404 236 "-" "Mozilla/5.0 (Windows NT 10.0) Chrome/158.0.0.0 Safari/537.36 Googlebot/2.1" 0 87037"#
    check(tokens(log, .network) == ["178.251.187.9"] && tokens(log, .secondaryAddress) == ["109.164.123.18"], "Access log adjacent IP addresses have separate categories without confusing browser versions for IPs")
    check(tokens(log, .bot) == ["Googlebot/2.1"] && tokens(log, .info).contains("Chrome/158.0.0.0") && !tokens(log, .agent).isEmpty,
          "Access log identifies browser products and emphasizes the declared bot inside a readable agent")
    check(tokens(log, .timestamp) == ["[10/Dec/2026:12:19:23 +0100]"] && tokens(log, .warning) == ["404"] && tokens(log, .path).contains("/wpad.dat"),
          "Access records separate complete timestamp, request, status and agent fields")
    let common = #"192.0.2.1 - - [10/Dec/2026:12:19:23 +0100] "GET / HTTP/2.0" 200 12 "-" "curl/8.7.1""#
    check(tokens(common, .bot) == ["curl/8.7.1"] && tokens(common, .network) == ["192.0.2.1"], "Common log without a virtual host recognizes a command-line agent")
    let json = #"{"remote_addr":"2001:db8::1","status":403,"user_agent":"Mozilla/5.0 (hello \"quoted\") HeadlessChrome/128.0.0.0"}"#
    check(tokens(json, .bot) == ["HeadlessChrome/128.0.0.0"] && tokens(json, .network) == ["2001:db8::1"] && tokens(json, .warning) == ["403"],
          "JSON agents preserve escaped quotes and versions while other structured fields retain highlighting")
    check(tokens("User-Agent: python-requests/2.32.0", .bot) == ["python-requests/2.32.0"]
          && tokens("user_agent=\"Bingbot\" status=500", .bot) == ["Bingbot"], "Text headers and key-value agent fields recognize automated clients")
    check(tokens("2001:db8::1 2001:db8::2 2001:db8::3", .secondaryAddress) == ["2001:db8::2"]
          && tokens("192.0.2.1 connects to 192.0.2.2", .secondaryAddress).isEmpty, "Only adjacent valid address fields alternate, including IPv6")
    check(tokens("Chrome/158.0.0.0 Safari/5.0.0.0", .network).isEmpty && tokens("192.0.2.1 ERROR /var/log/messages", .error) == ["ERROR"],
          "Unknown log formats keep generic highlighting without treating product versions as IPs")
    check(tokens("Dec 10 12:19:23 server sshd[123]: failed login 192.0.2.1", .timestamp) == ["Dec 10 12:19:23"], "BSD syslog dates are recognized without requiring an access-log layout")
    theme.highlighting = HighlightSettings(colors: ["secondaryAddress": 0x123456, "bot": 0xFF00FF], logFormattingEnabled: true)
    engine.configure(theme)
    check(engine.spans(in: log).contains { $0.group == .secondaryAddress && $0.color == 0x123456 }, "Profile can customize adjacent address colors")
    theme.highlighting?.customRules = [CustomHighlightRule(text: "Googlebot/2.1", color: 0xABCDEF)]
    engine.configure(theme)
    check(engine.spans(in: log).contains { $0.group == nil && $0.color == 0xABCDEF }, "Custom literal rules retain priority over detected log fields")
    theme.highlighting?.logFormattingEnabled = false; engine.configure(theme)
    check(tokens(log, .bot).isEmpty && tokens(log, .secondaryAddress).isEmpty && tokens(log, .network).contains("109.164.123.18"), "Log formatting can be disabled while generic highlighting remains enabled")
    do {
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(HighlightSettings())) as! [String: Any]
        old.removeValue(forKey: "logFormattingEnabled")
        let decoded = try JSONDecoder().decode(HighlightSettings.self, from: JSONSerialization.data(withJSONObject: old))
        check(decoded.logFormattingEnabled != false, "Older profiles inherit automatic log recognition")
    } catch { check(false, "Legacy log settings: \(error)") }

    // Exercise soft wraps through the native renderer, not just string matching.
    theme.highlighting = HighlightSettings(colors: ["bot": 0xFF00FF])
    engine.configure(theme)
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 400, height: 240))
    view.nativeBackgroundColor = .black; view.nativeForegroundColor = .white
    var observed: [String] = []
    view.outputHighlights = { text in
        observed.append(text)
        return engine.spans(in: text).map { ($0.range, themeNSColor($0.color)) }
    }
    func draw() -> Int {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 400, pixelsHigh: 240, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.black.setFill(); NSBezierPath(rect: view.bounds).fill()
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()
        var count = 0
        let bytes = bitmap.bitmapData!
        for y in 0..<240 { for x in 0..<400 {
            let offset = y * bitmap.bytesPerRow + x * 4
            if bytes[offset] > 170 && bytes[offset + 1] < 80 && bytes[offset + 2] > 170 { count += 1 }
        } }
        return count
    }
    view.feed(text: "\u{1b}[?25l" + log)
    check(draw() > 5 && observed.contains(where: { $0.trimmingCharacters(in: .whitespaces) == log }),
          "Native soft-wrapped log rows analyze the complete record and draw the bot color at the correct continuation offset")
    view.selectAll()
    check(view.getSelection()?.contains(log) == true, "Wrapped log highlighting preserves the exact copied record")
    observed = []; view.feed(text: "\u{1b}[?1049h" + log)
    _ = draw()
    check(observed.isEmpty, "Log recognition remains disabled in full-screen applications")
    check(engine.spans(in: String(repeating: "Googlebot/2.1 ", count: 2000)).isEmpty, "Oversized log records keep bounded highlighting work")
}
