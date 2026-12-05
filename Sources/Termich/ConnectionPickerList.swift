import AppKit
import SwiftUI

// Use the table's native double action so selection does not consume the gesture.
final class ConnectionPickerTable: NSTableView {
    override func keyDown(with event: NSEvent) {
        if (event.keyCode == 36 || event.keyCode == 76), let action = doubleAction {
            NSApp.sendAction(action, to: target, from: self)
        } else { super.keyDown(with: event) }
    }
}

struct ConnectionPickerList: NSViewRepresentable {
    let connections: [Connection]
    @Binding var selection: String?
    let onOpen: (Connection) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let table = ConnectionPickerTable()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("connection"))
        table.addTableColumn(column)
        table.headerView = nil
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.rowHeight = 52
        table.intercellSpacing = NSSize(width: 0, height: 3)
        table.backgroundColor = .clear
        table.allowsEmptySelection = true
        table.allowsMultipleSelection = false
        table.delegate = context.coordinator
        table.dataSource = context.coordinator
        table.target = context.coordinator
        table.doubleAction = #selector(Coordinator.openConnection(_:))
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = table
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let table = scroll.documentView as? NSTableView else { return }
        context.coordinator.parent = self
        context.coordinator.isUpdating = true
        defer { context.coordinator.isUpdating = false }
        if context.coordinator.displayed != connections {
            context.coordinator.displayed = connections
            table.reloadData()
        }
        let row = connections.firstIndex { $0.id == selection }
        if table.selectedRow != (row ?? -1) {
            if let row { table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false); table.scrollRowToVisible(row) }
            else { table.deselectAll(nil) }
        }
    }
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var parent: ConnectionPickerList
        var displayed: [Connection] = []
        var isUpdating = false
        init(_ parent: ConnectionPickerList) { self.parent = parent }
        func numberOfRows(in tableView: NSTableView) -> Int { parent.connections.count }
        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard parent.connections.indices.contains(row) else { return nil }
            let id = NSUserInterfaceItemIdentifier("connection-cell")
            let cell: NSTableCellView
            if let reused = tableView.makeView(withIdentifier: id, owner: self) as? NSTableCellView { cell = reused }
            else {
                cell = NSTableCellView(); cell.identifier = id
                let label = NSTextField(labelWithString: "")
                label.maximumNumberOfLines = 2
                label.lineBreakMode = .byTruncatingTail
                label.translatesAutoresizingMaskIntoConstraints = false
                cell.addSubview(label); cell.textField = label
                NSLayoutConstraint.activate([
                    label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
                    label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
                    label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
                ])
            }
            let connection = parent.connections[row]
            let text = NSMutableAttributedString(string: connection.label, attributes: [.font: NSFont.monospacedSystemFont(ofSize: 13, weight: .regular), .foregroundColor: NSColor.labelColor])
            text.append(NSAttributedString(string: "\n" + connection.detail, attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
            cell.textField?.attributedStringValue = text
            return cell
        }
        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !isUpdating, let table = notification.object as? NSTableView else { return }
            let row = table.selectedRow
            let id = parent.connections.indices.contains(row) ? parent.connections[row].id : nil
            if parent.selection != id { parent.selection = id }
        }
        @objc func openConnection(_ table: NSTableView) {
            let row = table.selectedRow
            guard parent.connections.indices.contains(row) else { return }
            parent.onOpen(parent.connections[row])
        }
    }
}
