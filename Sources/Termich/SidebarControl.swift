import AppKit
import SwiftUI

final class SidebarButton: NSButton {
    var mode = "Trvale"
    var toggle: () -> Void = {}
    var chooseMode: (String) -> Void = { _ in }
    var openSettings: () -> Void = {}
    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        setButtonType(.momentaryPushIn)
        image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: tr("Levý panel"))
        imagePosition = .imageOnly
        focusRingType = .none
        target = self; action = #selector(toggleSidebar)
        toolTip = tr("Levý panel · pravým kliknutím nastavit chování")
        setAccessibilityLabel(tr("Levý panel"))
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    @objc private func toggleSidebar() { toggle() }
    @objc private func selectMode(_ item: NSMenuItem) {
        guard let value = item.representedObject as? String else { return }
        mode = value; chooseMode(value)
    }
    @objc private func showSettings() { openSettings() }
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        for (value, label) in [("Trvale", "Trvale viditelný"), ("Kliknutí", "Zobrazit kliknutím"), ("Automaticky", "Automaticky skrývat")] {
            let item = NSMenuItem(title: tr(label), action: #selector(selectMode(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = value
            item.state = mode == value ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: tr("Nastavení…"), action: #selector(showSettings), keyEquivalent: "")
        settings.target = self; menu.addItem(settings)
        return menu
    }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event) }
        else { super.mouseDown(with: event) }
    }
    override func rightMouseDown(with event: NSEvent) {
        if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }
}

struct SidebarControl: NSViewRepresentable {
    @Binding var mode: String
    var tint: NSColor
    var toggle: () -> Void
    var openSettings: () -> Void
    func makeNSView(context: Context) -> SidebarButton { SidebarButton(frame: .zero) }
    func updateNSView(_ button: SidebarButton, context: Context) {
        button.mode = mode; button.contentTintColor = tint
        button.toggle = toggle; button.openSettings = openSettings
        button.chooseMode = { mode = $0 }
    }
}

struct SidebarSettings: View {
    @AppStorage("sidebarMode") private var mode = "Trvale"
    var body: some View {
        Text("Levý panel").font(.headline)
        Picker("Chování levého panelu", selection: $mode) {
            Text("Trvale viditelný").tag("Trvale")
            Text("Zobrazit kliknutím").tag("Kliknutí")
            Text("Automaticky skrývat").tag("Automaticky")
        }
    }
}

func checkSidebarControl(check: (Bool, String) -> Void) {
    let button = SidebarButton(frame: NSRect(x: 0, y: 0, width: 30, height: 30))
    var chosen = "", toggles = 0, openedSettings = false
    button.chooseMode = { chosen = $0 }; button.toggle = { toggles += 1 }
    button.openSettings = { openedSettings = true }
    let event = NSEvent.mouseEvent(with: .rightMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    if let menu = button.menu(for: event) {
        check(menu.items.prefix(3).map(\.state) == [.on, .off, .off], "Sidebar native context menu shows the selected visibility mode")
        menu.performActionForItem(at: 1)
        check(chosen == "Kliknutí" && button.mode == "Kliknutí", "Sidebar context-menu actions switch the persisted mode binding")
        menu.performActionForItem(at: 2)
        check(chosen == "Automaticky", "Sidebar context menu offers automatic hiding")
        menu.performActionForItem(at: 4)
        check(openedSettings, "Sidebar context menu also opens the main settings")
    } else { check(false, "Sidebar context menu is available on right-click") }
    button.performClick(nil)
    check(toggles == 1, "Sidebar left-click toggles visibility without opening the context menu")
}
