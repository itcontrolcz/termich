import AppKit
import SwiftUI

/// Native selectable output with a useful viewport, horizontal scrolling and
/// optional tail-following. Selection and manual scroll position survive appends.
struct UpdateLogView: NSViewRepresentable {
    let text: String
    @Binding var follow: Bool
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor
        let editor = NSTextView(frame: .zero)
        editor.isEditable = false
        editor.isSelectable = true
        editor.isRichText = false
        editor.allowsUndo = false
        editor.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        editor.textColor = .textColor
        editor.backgroundColor = .textBackgroundColor
        editor.textContainerInset = NSSize(width: 12, height: 10)
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = true
        editor.minSize = .zero
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.autoresizingMask = [.width]
        editor.textContainer?.containerSize = editor.maxSize
        editor.textContainer?.widthTracksTextView = false
        editor.setAccessibilityLabel(tr("Výpis aktualizace"))
        scroll.documentView = editor
        scroll.contentView.postsBoundsChangedNotifications = true
        context.coordinator.observer = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: scroll.contentView, queue: .main) { [weak coordinator = context.coordinator, weak scroll] _ in
            guard let coordinator, let scroll, !coordinator.updating, !Self.atEnd(scroll) else { return }
            // Avoid changing SwiftUI state inside an AppKit layout callback.
            DispatchQueue.main.async { [weak coordinator, weak scroll] in
                guard let coordinator, let scroll, !coordinator.updating, !Self.atEnd(scroll) else { return }
                if coordinator.parent.follow { coordinator.parent.follow = false }
            }
        }
        return scroll
    }
    static func atEnd(_ scroll: NSScrollView) -> Bool {
        guard let editor = scroll.documentView else { return true }
        return scroll.documentVisibleRect.maxY >= editor.bounds.maxY - 5
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? NSTextView else { return }
        let coordinator = context.coordinator
        coordinator.parent = self
        let shouldFollow = follow && (!coordinator.followed || (Self.atEnd(scroll) && editor.selectedRanges.allSatisfy { $0.rangeValue.length == 0 }))
        let position = scroll.contentView.bounds.origin
        coordinator.updating = true
        defer { coordinator.updating = false; coordinator.followed = follow }
        let old = editor.string
        if old != text {
            let selection = editor.selectedRanges
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular), .foregroundColor: NSColor.textColor]
            if text.hasPrefix(old) {
                editor.textStorage?.append(NSAttributedString(string: String(text.dropFirst(old.count)), attributes: attributes))
            } else { editor.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: attributes)) }
            let length = (editor.string as NSString).length
            editor.selectedRanges = selection.map { value in
                let range = value.rangeValue
                let start = min(range.location, length)
                return NSValue(range: NSRange(location: start, length: min(range.length, length - start)))
            }
            if let container = editor.textContainer { editor.layoutManager?.ensureLayout(for: container) }
        }
        if shouldFollow { editor.scrollRangeToVisible(NSRange(location: (editor.string as NSString).length, length: 0)) }
        else if old != text { scroll.contentView.scroll(to: position); scroll.reflectScrolledClipView(scroll.contentView) }
    }
    final class Coordinator {
        var parent: UpdateLogView
        var observer: NSObjectProtocol?
        var updating = false
        var followed = false
        init(_ parent: UpdateLogView) { self.parent = parent }
        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }
}
