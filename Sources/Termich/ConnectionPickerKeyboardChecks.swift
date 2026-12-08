import AppKit
import SwiftUI

func checkConnectionPickerKeyboard(in directory: URL, check: (Bool, String) -> Void) {
    let suite = "TermichPickerKeyboard." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let store = Store(historyLocation: directory.appendingPathComponent("picker-keyboard.json"), startInitial: false, preferences: preferences)
    store.preferredShell = "/bin/sh"
    let prefix = "termich-picker-check-"
    let connections = (1...30).map { Connection(kind: "ssh", target: String(format: "%@%02d.invalid", prefix, $0)) }
    store.history = connections
    store.showNew = true
    let host = NSHostingView(rootView: NewConnection(store: store))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 638, height: 508), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    defer { for session in store.sessions { session.stop() }; window.contentView = nil; window.close() }
    func pump() { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.06)); host.layoutSubtreeIfNeeded() }
    func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
        if let result = view as? T { return result }
        return view.subviews.lazy.compactMap { find(type, in: $0) }.first
    }
    window.makeKeyAndOrderFront(nil)
    pump()
    guard let field = find(ConnectionPickerSearchField.self, in: host),
          let list = find(ConnectionPickerTable.self, in: host) else {
        check(false, "Connection picker installs its searchable keyboard control")
        return
    }
    check(field.currentEditor() === window.firstResponder && field.currentEditor() != nil,
          "Opening the picker focuses its native search editor automatically")
    window.makeFirstResponder(field)
    guard let editor = field.currentEditor() as? NSTextView else {
        check(false, "Connection picker search has an active native field editor")
        return
    }
    func replace(_ value: String) {
        editor.insertText(value, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        pump()
    }
    func key(_ character: String, code: UInt16) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: character, charactersIgnoringModifiers: character, isARepeat: false, keyCode: code)!
        window.sendEvent(event)
        pump()
    }
    replace(prefix)
    check(list.numberOfRows == 31 && list.selectedRow == 0, "Typing a prefix filters connections and selects the first matching row")
    let caret = editor.selectedRange()
    key("\u{f701}", code: 125)
    check(list.selectedRow == 1 && editor.string == prefix && editor.selectedRange() == caret && window.firstResponder === editor,
          "Down moves the filtered selection while retaining search text, caret and typing focus")
    key("\u{f700}", code: 126)
    key("\u{f700}", code: 126)
    check(list.selectedRow == 0, "Up returns to the first match and stays within the list bounds")
    for _ in 0..<33 { key("\u{f701}", code: 125) }
    let visible = list.enclosingScrollView?.documentVisibleRect ?? .zero
    check(list.selectedRow == list.numberOfRows - 1 && visible.intersects(list.rect(ofRow: list.selectedRow)),
          "Repeated Down reaches the last match and scrolls the highlighted connection into view")
    key("\u{f702}", code: 123)
    check(list.selectedRow == list.numberOfRows - 1 && editor.selectedRange().location < caret.location,
          "Left remains normal text editing and does not change the highlighted connection")
    replace(connections[1].target)
    check(list.numberOfRows == 1 && list.selectedRow == 0, "Refining the search resets selection to a valid remaining match")
    key("\r", code: 36)
    check(store.sessions.count == 1 && store.active?.connection == connections[1] && !store.showNew,
          "Enter from the search editor opens exactly the highlighted connection once")
}
