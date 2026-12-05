import Foundation
import AppKit
import SwiftUI

func checkWorkspaceProfiles(in directory: URL, check: (Bool, String) -> Void) {
    let suite = "GreenTermWorkspaceChecks." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let store = Store(historyLocation: directory.appendingPathComponent("workspace-history.json"), startInitial: false, preferences: preferences)
    store.preferredShell = "/bin/sh"
    store.openDefaultShell()
    store.setPaneCount(4)
    check(store.visibleIDs.count == 4 && Set(store.visibleIDs).count == 4 && store.sessions.count == 4, "Four panes hold distinct live sessions")
    let fourth = store.visibleIDs[3]
    store.select(fourth)
    check(store.activeID == fourth, "Fourth pane can receive focus")
    store.openDefaultShell()
    check(store.visibleIDs.count == 4 && store.activeID != fourth && store.sessions.contains(where: { $0.id == fourth }), "New connection replaces focused fourth pane without ending previous session")
    let count = store.sessions.count
    store.setPaneCount(1)
    check(store.visibleIDs.count == 1 && store.sessions.count == count && store.sessions.allSatisfy { !$0.ended }, "Collapsing four panes preserves sessions")
    store.setPaneCount(3)
    check(store.visibleIDs.count == 3 && Set(store.visibleIDs).count == 3, "Three-pane layout uses distinct sessions")
    let active = store.visibleSessions[2]
    store.select(active.id)
    store.close(active)
    check(!store.visibleIDs.contains(active.id) && store.visibleIDs.count == 3 && store.active != nil, "Closing third pane fills from available background session")
    store.setPaneCount(4)
    store.sessions.forEach { $0.started = true }
    let host = NSHostingView(rootView: TerminalSplit(store: store))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    func layout() { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.15)); host.layoutSubtreeIfNeeded() }
    layout()
    let rectangles = store.visibleSessions.map { $0.terminal.convert($0.terminal.bounds, to: host) }
    let equalSize = rectangles.allSatisfy { abs($0.width - rectangles[0].width) < 1 && abs($0.height - rectangles[0].height) < 1 }
    check(rectangles.count == 4 && equalSize && abs(rectangles[0].minY - rectangles[2].minY) > 200 && abs(rectangles[0].minX - rectangles[1].minX) > 400, "Four rendered terminals form equal 2x2 grid")
    store.setPaneCount(3); layout()
    let columns = store.visibleSessions.map { $0.terminal.convert($0.terminal.bounds, to: host) }
    check(columns.count == 3 && abs(columns[0].width - columns[2].width) < 1 && abs(columns[0].minY - columns[2].minY) < 1 && columns[2].minX > columns[1].minX, "Three rendered terminals form equal columns")
    store.fontSize = 18
    check(store.sessions.allSatisfy { abs($0.terminal.font.pointSize - 18) < 0.1 }, "Font size updates all open sessions")
    do {
        let draftFromDefaults = store.makeProfileDraft()
        check(draftFromDefaults.fontName == store.fontName && draftFromDefaults.fontSize == 18 && store.importedThemes.isEmpty, "Profile editor starts with explicit effective font without saving changes")
        var fontless = ThemeCatalog.all[0]
        fontless.name = "Font default copy"
        try store.saveProfile(fontless)
        check(store.theme.fontName != nil && store.theme.fontSize == 18, "Saving profile stores its own font and size")
        store.removeImportedTheme(store.themeID)
        let original = ThemeCatalog.all[0]
        var draft = original
        draft.name = "Test profile"; draft.foreground = 0xABCDEF; draft.fontName = ""; draft.fontSize = 20
        try store.saveProfile(draft)
        check(store.importedThemes.count == 1 && store.theme.foreground == 0xABCDEF && ThemeCatalog.all[0] == original, "Custom profile saves without modifying built-in theme")
        check(store.sessions.allSatisfy { abs($0.terminal.font.pointSize - 20) < 0.1 }, "Profile font override applies to open sessions")
        var changed = store.theme; changed.foreground = 0x123456
        try store.saveProfile(changed)
        let reloaded = Store(historyLocation: directory.appendingPathComponent("workspace-history.json"), startInitial: false, preferences: preferences)
        check(reloaded.importedThemes.count == 1 && reloaded.theme.foreground == 0x123456 && reloaded.theme.fontSize == 20 && reloaded.fontSize == 18, "Edited profile and default font persist without duplicate profiles")
    } catch { check(false, "Profile persistence: \(error)") }
    window.close()
}
