import AppKit
import SwiftUI

func checkNewConnectionDoubleAction(in directory: URL, check: (Bool, String) -> Void) {
    let suite = "TermichConnectionAction." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let store = Store(historyLocation: directory.appendingPathComponent("double-action.json"), startInitial: false, preferences: preferences)
    preferences.set("/bin/sh", forKey: "defaultShell")
    store.preferredShell = "/bin/sh"
    let first = Connection(kind: "shell", target: "/bin/sh")
    let second = Connection(kind: "ssh", target: "demo.example.test")
    store.history = [second, first]
    check(store.candidates(configURL: directory.appendingPathComponent("absent-config")).first == first,
          "Default local shell is first even when the most recent session was SSH")
    store.showNew = true
    let host = NSHostingView(rootView: NewConnection(store: store))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 638, height: 508), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    defer { window.contentView = nil; window.close() }
    func table(in view: NSView) -> NSTableView? {
        if let result = view as? NSTableView { return result }
        return view.subviews.lazy.compactMap { table(in: $0) }.first
    }
    host.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.3))
    host.layoutSubtreeIfNeeded()
    guard let list = table(in: host), list.numberOfRows >= 2, let action = list.doubleAction else {
        check(false, "New connection list installs a native double-click action")
        return
    }
    check(true, "New connection list installs a native double-click action")
    list.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    check(store.sessions.isEmpty && store.showNew, "Selecting a connection does not open it")
    _ = NSApp.sendAction(action, to: list.target, from: list)
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    check(store.sessions.count == 1 && store.active?.connection == second && !store.showNew,
          "Native double-click action opens the selected connection and dismisses picker")
    store.showNew = true
    list.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
    let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
    list.keyDown(with: enter)
    check(store.sessions.count == 2 && store.active?.connection == first && !store.showNew,
          "Enter opens the highlighted connection from the native list")
    let shortcut = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .control, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\u{14}", charactersIgnoringModifiers: "t", isARepeat: false, keyCode: 17)!
    store.showNew = false
    var bytes: [UInt8] = []
    let terminal = store.active!.terminal
    terminal.inputSink = { bytes += $0 }
    terminal.keyDown(with: shortcut)
    check(!store.showNew && bytes == [20], "Control-T reaches the shell unchanged instead of opening a connection")
    terminal.feed(text: "\u{1b}[?1049h\u{1b}[?1000h")
    bytes = []
    terminal.keyDown(with: shortcut)
    check(!store.showNew && bytes == [20], "Control-T reaches MC for file selection")
    terminal.feed(text: "\u{1b}[?1000l\u{1b}[?1049l")
    list.deselectAll(nil)
    _ = NSApp.sendAction(action, to: list.target, from: list)
    check(store.sessions.count == 2, "Empty connection selection opens no session")
}
