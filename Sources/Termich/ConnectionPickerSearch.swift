import AppKit
import SwiftUI

// A text field's native editor consumes Up/Down before SwiftUI onMoveCommand.
// Route those editing commands to the picker while retaining the typing focus.
final class ConnectionPickerSearchField: NSTextField {
    private var requestedFocus = false
    var onReverseSearch: (() -> Void)?
    private var reverseSearchMonitor: Any?
    deinit { if let reverseSearchMonitor { NSEvent.removeMonitor(reverseSearchMonitor) } }
    func handleReverseSearch(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .control, .option, .shift]) == .control,
              event.charactersIgnoringModifiers?.lowercased() == "r" || event.characters == "\u{12}",
              let onReverseSearch else { return false }
        onReverseSearch(); return true
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let reverseSearchMonitor { NSEvent.removeMonitor(reverseSearchMonitor); self.reverseSearchMonitor = nil }
        if window != nil {
            reverseSearchMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      let editor = self.currentEditor(), window.firstResponder === editor else { return event }
                return self.handleReverseSearch(event) ? nil : event
            }
        }
        guard window != nil, !requestedFocus else { return }
        requestedFocus = true
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            window.makeFirstResponder(self)
        }
    }
}

struct ConnectionPickerSearch: NSViewRepresentable {
    @Binding var text: String
    let onMove: (Int) -> Void
    let onSubmit: () -> Void
    let onCancel: () -> Void
    var placeholder = "Hledat shell, SSH alias nebo user@host…"
    var onReverseSearch: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> ConnectionPickerSearchField {
        let field = ConnectionPickerSearchField()
        field.isEditable = true
        field.isSelectable = true
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.delegate = context.coordinator
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setAccessibilityLabel(tr(placeholder))
        return field
    }
    func updateNSView(_ field: ConnectionPickerSearchField, context: Context) {
        context.coordinator.parent = self
        field.onReverseSearch = onReverseSearch
        field.placeholderString = tr(placeholder)
        if field.stringValue != text { field.stringValue = text }
    }
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ConnectionPickerSearch
        init(_ parent: ConnectionPickerSearch) { self.parent = parent }
        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.moveDown(_:)): parent.onMove(1)
            case #selector(NSResponder.moveUp(_:)): parent.onMove(-1)
            case #selector(NSResponder.insertNewline(_:)): parent.onSubmit()
            case #selector(NSResponder.cancelOperation(_:)): parent.onCancel()
            default: return false // Preserve typing, caret navigation and editing shortcuts.
            }
            return true
        }
    }
}
