import Foundation
import AppKit

func checkOutputHighlighting(in directory: URL, check: (Bool, String) -> Void) {
    var theme = ThemeCatalog.all[0]
    let engine = OutputHighlighter(theme: theme)
    func matched(_ text: String, _ group: HighlightGroup) -> [String] {
        engine.spans(in: text).filter { $0.group == group }.map { (text as NSString).substring(with: $0.range) }
    }
    check(matched("ERROR fatal failed failure panic denied", .error).count == 6
          && matched("warning WARN deprecated", .warning).count == 3
          && matched("OK yes SUCCESS successful passed", .success).count == 5
          && matched("INFO2", .info) == ["INFO2"] && matched("debug trace", .debug).count == 2,
          "Highlights status groups across case and log formats")
    check(matched("terror successfulness warningly", .error).isEmpty
          && matched("terror successfulness warningly", .success).isEmpty,
          "Status rules respect word boundaries")
    let addresses = "192.168.1.1 999.1.2.3 2001:db8::1 ::1 aa:bb:cc:dd:ee:ff aabb.ccdd.eeff 12:35:10"
    let networks = matched(addresses, .network) + matched(addresses, .secondaryAddress)
    check(networks.contains("192.168.1.1") && networks.contains("2001:db8::1") && networks.contains("::1")
          && networks.contains("aa:bb:cc:dd:ee:ff") && networks.contains("aabb.ccdd.eeff")
          && !networks.contains("999.1.2.3") && !networks.contains("12:35:10"),
          "Validates IPv4 and IPv6 and recognizes MAC formats without coloring clock times as addresses")
    check(matched("2026-12-06T12:35:10Z DEBUG", .timestamp) == ["2026-12-06T12:35:10Z"]
          && matched("https://example.test/error /srv/app", .path).count == 2,
          "Recognizes timestamps, URLs and paths with stable priority")
    let encoded = "/" + String(repeating: "AbCdEfGhIjKlMnOp", count: 3)
    let joinedPrompt = encoded + "root@server:/usr/local/etc # "
    check(matched(joinedPrompt, .path) == ["/usr/local/etc"],
          "Wrapped encoded output is not mistaken for a path or allowed to swallow an adjacent prompt")
    check(matched("AAAA+/BBBBCCCCDDDDEEEEFFFF====", .path).isEmpty
          && matched(encoded + "==", .path).isEmpty,
          "Base64 slashes and padded key fragments stay unhighlighted")
    check(matched("root@host:/usr/local/etc# cat /var/keys/default.pub", .path) == ["/usr/local/etc", "/var/keys/default.pub"]
          && matched("cd /u; ./script.sh ../config ~/Documents /", .path) == ["/u", "./script.sh", "../config", "~/Documents"],
          "Prompt separators, partial paths and relative paths remain correctly delimited")
    check(matched("10 / 2 and a/b", .path).isEmpty,
          "Division operators and slashes inside ordinary tokens are not classified as paths")
    let domainText = "www.lavaliere.sk eshop.agados.cz a.b.example.co.uk example.technology xn--bcher-kva.de žluťoučký.cz"
    check(matched(domainText, .domain) == domainText.components(separatedBy: " "), "Recognizes bare domains, nested subdomains, long TLDs, IDNs and punycode")
    check(matched("config.ini error.log start.sh /etc/example.cz 192.168.1.1 Chrome/142.0.0.0 invalid..example.com -bad.example.cz example.invalidsuffix", .domain).isEmpty,
          "Domain highlighting avoids paths, file names, IPs, versions and malformed names")
    check(matched("https://www.example.com/test", .domain).isEmpty && matched("https://www.example.com/test", .path) == ["https://www.example.com/test"], "Full URLs retain their existing path color without fragmented domain overlays")
    let log = #"www.lavaliere.sk 190.237.0.46 - - [10/Dec/2026:11:36:51 +0100] "GET /path HTTP/2.0" 200 12850"#
    check(matched(log, .domain) == ["www.lavaliere.sk"] && matched(log, .success) == ["200"], "Real access log highlights the host and the status code rather than response sizes")
    check(matched("HTTP/2 204 HTTP/1.1 201", .success) == ["204", "201"]
          && matched("HTTP/1.1 101 HTTP/2 301 HTTP/2 304", .info) == ["101", "301", "304"]
          && matched("HTTP/1.1 403 HTTP/2 404 HTTP/2 429", .warning) == ["403", "404", "429"]
          && matched("HTTP/1.1 500 HTTP/2 502 HTTP/2 503", .error) == ["500", "502", "503"], "HTTP status classes use success, redirect/information, warning and error colors")
    check(matched(#"{"status":403} status_code=500 http.status_code=200 response_status:301"#, .warning) == ["403"]
          && matched(#""POST /submit" 503 403"#, .error) == ["503"]
          && matched("200 301 403 500 size=403 port=500 HTTP/2 2000", .success).isEmpty
          && matched("200 301 403 500 size=403 port=500 HTTP/2 2000", .warning).isEmpty,
          "Status recognition requires HTTP/log fields and does not color arbitrary numbers")
    let examples: [(String, HighlightGroup, String)] = [
        ("drwxr-xr-x 3 root wheel 512 Dec 6 12:35 Moje složky", .directory, "Moje složky"),
        ("drwxr-xr-x@ 2 me staff 64 2026-12-06 12:35:10 +0100 Projects", .directory, "Projects"),
        ("-rwxr-xr-x 1 me staff 128 Dec 6 2026 start.sh", .executable, "start.sh"),
        ("-rw-r--r-- 1 me staff 1.5K Dec 6 2026 config.ini", .file, "config.ini"),
        ("lrwxr-xr-x 1 me staff 11 Dec 6 12:35 current -> /srv/app", .link, "current")
    ]
    check(examples.allSatisfy { matched($0.0, $0.1) == [$0.2] }, "Long listings distinguish directories, executables, regular files and symlinks with Unicode and spaces")
    let listing = examples[0].0
    check(matched(listing, .permissions) == ["drwxr-xr-x"] && matched(listing, .owner) == ["root", "wheel"]
          && matched(listing, .size) == ["512"] && matched(listing, .timestamp) == ["Dec 6 12:35"],
          "Long listings distinguish permissions, owner, group, size and date")
    check(engine.spans(in: "Documents Projects start.sh").isEmpty, "Does not invent file types for ambiguous plain names")
    var settings = HighlightSettings()
    settings.colors[HighlightGroup.error.rawValue] = 0xFF00FF
    settings.customRules = [CustomHighlightRule(text: "žlutý ERROR", color: 0x123456)]
    theme.highlighting = settings; engine.configure(theme)
    let unicode = "🐟 žlutý ERROR and error"
    let spans = engine.spans(in: unicode)
    check(spans.first?.color == 0x123456 && (unicode as NSString).substring(with: spans.first!.range) == "žlutý ERROR"
          && spans.contains { $0.group == .error && $0.color == 0xFF00FF },
          "Custom phrases take priority and preserve UTF-16 ranges after emoji")
    settings.disabledGroups = [.error]; theme.highlighting = settings; engine.configure(theme)
    check(matched("ERROR INFO", .error).isEmpty && !matched("ERROR INFO", .info).isEmpty, "Group switches disable only the selected category")
    settings.disabledGroups = [.domain]; settings.colors["domain"] = 0x123456
    theme.highlighting = settings; engine.configure(theme)
    check(matched("eshop.agados.cz HTTP/2 200", .domain).isEmpty && matched("eshop.agados.cz HTTP/2 200", .success) == ["200"], "Domain group can be disabled independently from HTTP status coloring")
    settings.disabledGroups = []; theme.highlighting = settings; engine.configure(theme)
    check(engine.spans(in: "eshop.agados.cz").contains { $0.group == .domain && $0.color == 0x123456 }, "Domain highlighting uses the profile's custom color")
    settings.enabled = false; theme.highlighting = settings; engine.configure(theme)
    check(engine.spans(in: OutputHighlighter.preview).isEmpty, "Profile master switch disables all highlighting")
    engine.configure(ThemeCatalog.all[0])
    _ = engine.spans(in: "ERROR cached")
    let analyses = engine.analysisCount
    for _ in 0..<10000 { _ = engine.spans(in: "ERROR cached") }
    check(engine.analysisCount == analyses, "Repeated rendering reuses cached line analysis")
    for i in 0..<300 { _ = engine.spans(in: "INFO line \(i)") }
    let before = engine.analysisCount
    _ = engine.spans(in: "ERROR cached")
    check(engine.analysisCount == before + 1 && engine.spans(in: String(repeating: "x", count: 17000)).isEmpty,
          "Highlight cache evicts old lines and oversized input is bounded")

    // Exercise actual native drawing, including original SGR foreground/background,
    // mixed-color lines and alternate screen exclusion.
    var drawTheme = ThemeCatalog.all[0]
    drawTheme.highlighting = HighlightSettings(colors: ["error": 0xFF00FF, "info": 0xFF00FF])
    let session = Session(Connection(kind: "shell", target: "/bin/sh"), theme: drawTheme)
    let view = session.terminal
    func magentaPixels(_ text: String, paused: Bool = false) -> Int {
        view.highlightingPaused = paused
        view.feed(text: "\u{1b}[0m\u{1b}[2J\u{1b}[H" + text)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: 650, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return 0 }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.cgContext.textMatrix = .identity
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()
        guard let bytes = bitmap.bitmapData else { return 0 }
        var count = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let offset = y * bitmap.bytesPerRow + x * 4
                if bytes[offset] > 170 && bytes[offset + 1] < 80 && bytes[offset + 2] > 170 { count += 1 }
            }
        }
        return count
    }
    check(magentaPixels("ERROR plain") > 5 && magentaPixels("ERROR plain", paused: true) == 0,
          "Native renderer highlights plain text and quick pause restores original appearance")
    check(magentaPixels("\u{1b}[31mERROR colored\u{1b}[0m") == 0
          && magentaPixels("\u{1b}[44mERROR background\u{1b}[0m") == 0
          && magentaPixels("\u{1b}[31mERROR\u{1b}[0m INFO") > 5,
          "Explicit program colors and backgrounds win while plain spans on mixed-color lines still highlight")
    check(magentaPixels("\u{1b}[?1049hERROR full screen") == 0, "Alternate screen editors are excluded from highlighting")
    view.feed(text: "\u{1b}[?1049l\u{1b}[0m\u{1b}[2J\u{1b}[HERROR original text")
    view.selectAll()
    check(view.getSelection()?.contains("ERROR original text") == true && view.getTerminal().getCharData(col: 0, row: 0)?.attribute.fg == .defaultColor,
          "Highlighting preserves original text, copy selection and terminal attributes")

    let preview = HighlightPreviewMount(frame: NSRect(x: 0, y: 0, width: 660, height: 190))
    preview.configure(theme: drawTheme, compact: false)
    preview.setFrameSize(NSSize(width: 520, height: 190))
    preview.layoutSubtreeIfNeeded()
    check(preview.terminal.getTerminal().cols > 40 && preview.terminal.getTerminal().getLine(row: 0)?.translateToString(trimRight: true).contains("192.168.1.10") == true,
          "Actual preview refits the terminal grid after native layout and retains full sample lines")
    let light = ThemeCatalog.all.first { $0.light }!
    preview.configure(theme: light, compact: true)
    check(preview.terminal.layer?.backgroundColor == themeNSColor(light.background).cgColor
          && OutputHighlighter.color(.file, in: light) == light.foreground,
          "Preview background follows the profile and light-theme file names remain legible")
    let suite = "TermichHighlightChecks." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let store = Store(historyLocation: directory.appendingPathComponent("highlight-history.json"), startInitial: false, preferences: preferences)
    var draft = store.makeProfileDraft(); draft.highlighting = HighlightSettings(disabledGroups: [.debug], colors: ["error": 0x123456], customRules: [CustomHighlightRule(text: "SERVICE", color: 0x987654)])
    do {
        try store.saveProfile(draft)
        let reloaded = Store(historyLocation: directory.appendingPathComponent("highlight-history.json"), startInitial: false, preferences: preferences)
        check(reloaded.theme.highlighting == draft.highlighting, "Profile persists group switches, colors and custom phrases")
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as! [String: Any]
        object.removeValue(forKey: "highlighting")
        let legacy = try JSONDecoder().decode(TerminalTheme.self, from: JSONSerialization.data(withJSONObject: object))
        check(legacy.highlighting == nil && !OutputHighlighter(theme: legacy).spans(in: "ERROR").isEmpty,
              "Earlier and imported color profiles inherit automatic highlighting without losing compatibility")
        store.highlightingPaused = true
        store.open(Connection(kind: "shell", target: "/bin/sh"))
        check(store.active?.terminal.highlightingPaused == true, "New sessions inherit the current quick-pause state")
    } catch { check(false, "Highlight profile persistence: \(error)") }
}
