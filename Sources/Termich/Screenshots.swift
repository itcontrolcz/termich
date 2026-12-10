import AppKit
import SwiftUI

// Render real application views with synthetic sessions. No shell or SSH process is started.
func exportScreenshots(to path: String) -> Never {
    _ = NSApplication.shared
    let output = URL(fileURLWithPath: path, isDirectory: true)
    let suite = "TermichScreenshots." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let fixtureDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("termich-screenshot-history-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: fixtureDirectory) }
    let sampleHistory = CommandHistory(url: fixtureDirectory.appendingPathComponent("history.sqlite"), preferences: preferences)
    let store = Store(historyLocation: fixtureDirectory.appendingPathComponent("connections.json"), startInitial: false, preferences: preferences, commandHistory: sampleHistory)
    func capture<V: View>(_ view: V, name: String, width: CGFloat, height: CGFloat, appearance: NSAppearance.Name = .darkAqua, feed: (() -> Void)? = nil) throws {
        let host = NSHostingView(rootView: view.environment(\.locale, Locale(identifier: "en")).frame(width: width, height: height))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        window.orderFront(nil)
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        host.layoutSubtreeIfNeeded()
        feed?()
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        store.sessions.forEach { $0.terminal.needsDisplay = true; $0.terminal.displayIfNeeded() }
        host.displayIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        // NSHostingView's cache can omit AppKit representable contents. Render each
        // terminal through its native draw method into the same snapshot context.
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        if let context = NSGraphicsContext.current?.cgContext {
            context.textMatrix = .identity
            context.setTextDrawingMode(.fill)
            context.setAlpha(1)
            context.setBlendMode(.normal)
            func terminals(in view: NSView) -> [TerminalSurface] {
                (view as? TerminalSurface).map { [$0] } ?? view.subviews.flatMap { terminals(in: $0) }
            }
            for terminal in terminals(in: host) {
                let rect = terminal.convert(terminal.bounds, to: host)
                context.saveGState()
                context.translateBy(x: rect.minX, y: host.bounds.height - rect.maxY)
                terminal.draw(terminal.bounds)
                context.restoreGState()
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: output.appendingPathComponent(name))
        window.contentView = nil
        window.close()
    }
    do {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let sshDirectory = fixtureDirectory.appendingPathComponent("ssh")
        try FileManager.default.createDirectory(at: sshDirectory.appendingPathComponent("conf.d"), withIntermediateDirectories: true)
        let sshRoot = sshDirectory.appendingPathComponent("config")
        try "Include conf.d/*.conf\n\nHost *\n    ServerAliveInterval 30\n    AddKeysToAgent yes\n".write(to: sshRoot, atomically: true, encoding: .utf8)
        try "Host web-production\n    HostName web.example.test\n    User deploy\n    IdentityFile ~/.ssh/id_ed25519\n".write(to: sshDirectory.appendingPathComponent("conf.d/servers.conf"), atomically: true, encoding: .utf8)
        try capture(SSHConfigEditor(root: sshRoot), name: "ssh-editor.png", width: 940, height: 640)
        try capture(SSHConfigEditor(root: sshRoot, initialQuery: "deploy"), name: "ssh-search.png", width: 940, height: 640)
        for name in ["web-production", "web-staging", "database", "local-shell"] {
            let session = Session(Connection(kind: "ssh", target: name), theme: store.theme)
            session.started = true // Prevent TerminalHost from starting a real process.
            session.title = name
            store.sessions.append(session)
        }
        store.selected = store.sessions[0].id
        store.secondary = store.sessions[1].id
        store.linkedScrollIDs = Set(store.visibleIDs)
        func feedDemo() {
            for (i, session) in store.sessions.enumerated() {
                session.terminal.feed(text: "\u{1B}[2J\u{1B}[H\u{1B}[1mdeploy@\(session.title)\u{1B}[0m ~ % cat app.conf\r\n\r\n# Application configuration\r\nenvironment = \(i == 0 ? "production" : "staging")\r\nlisten = 0.0.0.0:8080\r\nworkers = \(i == 0 ? 8 : 2)\r\nlog_level = info\r\n\r\n\u{1B}[32m✓ Configuration valid\u{1B}[0m\r\n\r\ndeploy@\(session.title) ~ % ")
            }
        }
        try capture(ContentView(store: store).environment(\.terminalTheme, store.theme).environment(\.applicationTheme, store.applicationTheme), name: "workspace.png", width: 1400, height: 850, feed: feedDemo)
        store.applicationThemeID = "nord"
        store.themeID = "homebrew"
        try capture(ContentView(store: store).environment(\.terminalTheme, store.theme).environment(\.applicationTheme, store.applicationTheme), name: "nord-app-homebrew-terminal.png", width: 1400, height: 850, feed: feedDemo)
        try capture(VStack(alignment: .leading, spacing: 16) {
            ApplicationAppearanceSettings(store: store)
            Divider()
            Text("Terminal profile").font(.headline)
            ThemePreview(theme: store.theme)
        }.padding(24).foregroundStyle(store.applicationTheme.foregroundColor).background(store.applicationTheme.backgroundColor), name: "independent-appearance-settings.png", width: 750, height: 450)
        store.applicationThemeID = ""
        store.themeID = "nord"
        try capture(HighlightPreview(theme: store.theme, logSample: true), name: "log-highlighting.png", width: 1100, height: 180)
        store.additionalPanes = [store.sessions[2].id, store.sessions[3].id]
        try capture(ContentView(store: store).environment(\.terminalTheme, store.theme).environment(\.applicationTheme, store.applicationTheme), name: "four-panes.png", width: 1400, height: 950, feed: feedDemo)
        store.themeID = "dracula"
        try capture(ProfileEditor(store: store).foregroundStyle(Color.primary).background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.dark), name: "profile-editor.png", width: 710, height: 620)
        let gallery = VStack(spacing: 16) {
            ForEach(0..<(ThemeCatalog.all.count / 2), id: \.self) { row in
                HStack(spacing: 16) {
                    ThemePreview(theme: ThemeCatalog.all[row * 2])
                    ThemePreview(theme: ThemeCatalog.all[row * 2 + 1])
                }
            }
        }.padding(24).frame(width: 1100, height: 1040).background(themeColor(0x15181D)).preferredColorScheme(.dark)
        try capture(gallery, name: "themes.png", width: 1100, height: 1040)
        let highlighting = HighlightProfileEditor(theme: .constant(ThemeCatalog.all[0]))
            .padding(24).frame(width: 710, height: 700).background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.dark)
        try capture(highlighting, name: "highlighting-settings.png", width: 710, height: 700)
        store.optionMetaMode = .left
        try capture(KeyboardSettings(store: store).foregroundStyle(Color.primary).background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.dark), name: "keyboard-settings.png", width: 710, height: 300)
        store.promptStyle = "git"
        try capture(PromptSettings(store: store).foregroundStyle(Color.primary).background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.dark), name: "prompt-settings.png", width: 710, height: 410)
        for command in ["sudo systemctl status nginx", "journalctl -u nginx --since today", "sudo systemctl restart app-worker", "systemctl list-units --type=service", "cat /etc/nginx/nginx.conf", "systemctl is-active postgresql", "sudo systemctl reload nginx", "systemctl status nginx && systemctl status app-worker"] {
            sampleHistory.record(command, connection: Connection(kind: "ssh", target: "web-production"))
        }
        _ = sampleHistory.search("", connection: nil, limit: 200)
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        store.themeID = "homebrew-blue"
        store.openCommandHistory(); store.historyQuery = "systemctl"
        try capture(ContentView(store: store).environment(\.terminalTheme, store.theme).environment(\.applicationTheme, store.applicationTheme), name: "command-history.png", width: 1400, height: 850)
        for (index, session) in store.sessions.enumerated() {
            session.title = "mc [deploy@\(session.connection.target)]:/srv/\(index == 2 ? "database" : "app")/config"
        }
        let connections = VStack(spacing: 4) {
            ForEach(store.sessions) { session in
                SessionRow(session: session, selected: session.id == store.selected, select: {}, close: {})
            }
        }.padding(.vertical, 12).frame(width: 290).background(store.theme.sidebarColor).foregroundStyle(store.theme.foregroundColor)
        try capture(connections.environment(\.terminalTheme, store.theme).environment(\.applicationTheme, store.applicationTheme), name: "connection-details.png", width: 290, height: 224)
        // Preview the real updater using a harmless local fake, never the user's brew.
        let previewPrefix = fixtureDirectory.appendingPathComponent("preview-brew")
        let previewBin = previewPrefix.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: previewBin, withIntermediateDirectories: true)
        let marker = previewBin.appendingPathComponent("preview-running")
        try Data().write(to: marker)
        let executable = previewBin.appendingPathComponent("brew")
        let previewScript = """
        #!/bin/sh
        if [ "$1" = update ]; then printf '==> Updating Homebrew...\\nAlready up-to-date.\\n'; exit 0; fi
        printf '==> Fetching downloads for: termich\\n==> swift build --configuration release\\nBuilding for production...\\n'
        for n in 1 2 3 4 5 6 7 8 9 10 11 12; do printf '[%s/16] Compiling Termich module\\n' "$n"; done
        while [ -f "$(dirname "$0")/preview-running" ]; do sleep 0.1; done
        exit 1
        """
        try previewScript.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let progress = HomebrewUpdates(installation: HomebrewInstallation(prefix: previewPrefix))
        progress.start()
        let deadline = Date().addingTimeInterval(2)
        while progress.activity != .building && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        try capture(HomebrewUpdateView(updates: progress).foregroundStyle(Color.primary).background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.light), name: "homebrew-update.png", width: 840, height: 680, appearance: .aqua)
        try capture(HomebrewUpdateView(updates: progress).foregroundStyle(Color.primary).background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.dark), name: "homebrew-update-dark.png", width: 840, height: 680)
        try FileManager.default.removeItem(at: marker)
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        preferences.removePersistentDomain(forName: suite)
        print("Exported application screenshots to \(output.path)")
        exit(0)
    } catch {
        preferences.removePersistentDomain(forName: suite)
        fputs("Screenshot export failed: \(error)\n", stderr)
        exit(1)
    }
}
