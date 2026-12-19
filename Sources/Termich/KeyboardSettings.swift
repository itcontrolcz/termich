import AppKit
import SwiftUI

enum OptionMetaMode: String, CaseIterable {
    case none, both, left, right
    var title: String {
        switch self {
        case .none: return tr("Žádnou")
        case .both: return tr("Obě klávesy Option")
        case .left: return tr("Jen levou klávesu Option")
        case .right: return tr("Jen pravou klávesu Option")
        }
    }
    func matches(_ flags: NSEvent.ModifierFlags) -> Bool {
        guard flags.contains(.option) else { return false }
        // NX_DEVICELALTKEYMASK / NX_DEVICERALTKEYMASK, Apple's IOLLEvent.h.
        switch self {
        case .none: return false
        case .both: return true
        case .left: return flags.rawValue & 0x20 != 0
        case .right: return flags.rawValue & 0x40 != 0
        }
    }
}

struct KeyboardSettings: View {
    @ObservedObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Klávesnice").font(.headline)
            Picker("Používat Option jako Meta", selection: $store.optionMetaMode) {
                ForEach(OptionMetaMode.allCases, id: \.self) { mode in Text(mode.title).tag(mode) }
            }
            Text("Vybraná klávesa Option odesílá Escape před znakem pro zkratky Meta v shellu a aplikacích. Ostatní klávesa Option dál píše znaky podle rozložení klávesnice.")
                .foregroundStyle(.secondary)
            Text("Změna platí okamžitě pro otevřené i nové terminály. Option se šipkami dál přeskakuje po slovech.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            Picker("Command completion", selection: $store.completionMode) {
                Text("Native shell").tag("shell")
                Text("Termich suggestions").tag("termich")
            }
            Text("Down enters suggestions. Up and Down select a row; Enter inserts it without running. A mouse click selects and inserts a row. Tab remains shell completion; Escape closes suggestions.")
                .font(.caption).foregroundStyle(.secondary)
            Text("SSH sessions use this connection's command history and common command names. Remote files and installed programs are completed by the native shell.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            Picker(tr("Ctrl+R command history"), selection: $store.historySearchMode) {
                Text(tr("This connection / All Termich history")).tag("termich")
                Text(tr("Native shell")).tag("shell")
            }
            Text(tr("Ctrl+R opens this connection’s command list. Press again for all Termich commands, and again to return. The optional csh integration also includes live shell history. Enter inserts without running; Escape keeps the draft.")).font(.caption).foregroundStyle(.secondary)
            Spacer()
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
    }
}

func checkOptionMeta(check: (Bool, String) -> Void) {
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 300))
    var bytes: [UInt8] = []
    view.inputSink = { bytes += $0 }
    let left = NSEvent.ModifierFlags.option.union(.init(rawValue: 0x20))
    let right = NSEvent.ModifierFlags.option.union(.init(rawValue: 0x40))
    func key(_ flags: NSEvent.ModifierFlags, text: String = "∫", raw: String = "b") {
        bytes = []
        view.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: text, charactersIgnoringModifiers: raw, isARepeat: false, keyCode: 11)!)
    }
    view.optionMetaMode = .none; key(left)
    check(bytes == Array("∫".utf8), "Option Meta disabled preserves keyboard-layout characters")
    view.optionMetaMode = .left; key(left)
    check(bytes == [27, 98], "Left Option Meta emits Escape plus the unmodified character")
    key(right)
    check(bytes == Array("∫".utf8), "Right Option remains available for characters in left-only Meta mode")
    view.optionMetaMode = .right; key(left)
    check(bytes == Array("∫".utf8), "Left Option remains available for characters in right-only Meta mode")
    key(right)
    check(bytes == [27, 98], "Right Option Meta emits the same standard Meta sequence")
    view.optionMetaMode = .both; key(.option)
    check(bytes == [27, 98], "Both-Option Meta also accepts generic Option flags from remapped keyboards")
    key(left.union(.control), text: "\u{1}", raw: "a")
    check(bytes == [27, 1], "Meta-Control retains the Control character after Escape")
    view.optionMetaMode = .left; key(right.union(.control), text: "@", raw: "2")
    check(bytes == [64], "Unused Option side preserves Czech Option-Control character input")
    let suite = "TermichMetaChecks." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let store = Store(historyLocation: FileManager.default.temporaryDirectory.appendingPathComponent(suite + ".json"), startInitial: false, preferences: preferences)
    store.open(Connection(kind: "shell", target: "/bin/zsh"))
    store.optionMetaMode = .right
    check(store.active?.terminal.optionMetaMode == .right && preferences.string(forKey: "optionMetaMode") == "right",
          "Option Meta preferences persist and update an already open terminal")
    store.open(Connection(kind: "shell", target: "/bin/sh"))
    check(store.active?.terminal.optionMetaMode == .right, "New terminals inherit the configured Option Meta side")
}
