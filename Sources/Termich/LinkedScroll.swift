import SwiftUI
import Foundation
import AppKit
import SwiftTerm

enum ScrollBoundary { case top, bottom }

struct ScrollRequest {
    var amount: Int // Positive moves down.
    var boundary: ScrollBoundary? = nil
    var page = false
    var fromWheel = false
    var x: Double = 0.5
    var y: Double = 0.5
    var isMomentum = false
}

extension TerminalSurface {
    var applicationHandlesScroll: Bool { getTerminal().isCurrentBufferAlternate || getTerminal().mouseMode != .off }
    var needsPageScrolling: Bool { getTerminal().isCurrentBufferAlternate && getTerminal().mouseMode == .off }
    func performScroll(_ request: ScrollRequest, pageLines: Int? = nil) {
        guard request.amount != 0 else { return }
        let terminal = getTerminal()
        if let boundary = request.boundary {
            if applicationHandlesScroll {
                let prefix = terminal.applicationCursor ? "\u{1B}O" : "\u{1B}["
                send(txt: prefix + (boundary == .top ? "H" : "F"))
            } else {
                scroll(toPosition: boundary == .top ? 0 : 1)
            }
            return
        }
        let amount = request.fromWheel && applicationHandlesScroll
            ? (request.amount < 0 ? -1 : 1) : min(max(request.amount, -5000), 5000)
        if applicationHandlesScroll {
            if request.page || needsPageScrolling {
                // Navigation only, and only while a full-screen/mouse-aware program is active.
                let code = amount < 0 ? "\u{1B}[5~" : "\u{1B}[6~"
                for _ in 0..<min(abs(amount), 20) { send(txt: code) }
            } else {
                let x = min(max(Int(request.x * Double(terminal.cols)), 0), terminal.cols - 1)
                let y = min(max(Int(request.y * Double(terminal.rows)), 0), terminal.rows - 1)
                for _ in 0..<min(abs(amount), 200) {
                    terminal.sendEvent(buttonFlags: amount < 0 ? 64 : 65, x: x, y: y,
                        pixelX: Int(request.x * Double(bounds.width)), pixelY: Int(request.y * Double(bounds.height)))
                }
            }
        } else {
            let lines = request.page ? abs(amount) * (pageLines ?? max(1, terminal.rows - 1)) : abs(amount)
            if amount < 0 { scrollUp(lines: lines) } else { scrollDown(lines: lines) }
        }
    }
}

extension Store {
    var linkedVisibleSessions: [Session] { visibleSessions.filter { linkedScrollIDs.contains($0.id) && !$0.ended } }
    func toggleScrollLink(_ id: UUID) {
        if linkedScrollIDs.contains(id) { linkedScrollIDs.remove(id) } else { linkedScrollIDs.insert(id) }
    }
    func handleScroll(from source: Session, request: ScrollRequest) {
        guard !source.ended, request.amount != 0 else { return }
        let linked = linkedVisibleSessions
        let group = linkedScrollIDs.contains(source.id) && linked.count >= 2 ? linked : [source]
        if request.boundary != nil {
            for session in group { session.terminal.performScroll(request) }
            return
        }
        var action = request
        let applicationGroup = group.contains { $0.terminal.applicationHandlesScroll }
        if request.fromWheel && request.isMomentum && applicationGroup { return }
        if group.contains(where: { $0.terminal.needsPageScrolling }) {
            action.page = true
            action.amount = request.amount < 0 ? -1 : 1
            if action.fromWheel {
                let now = ProcessInfo.processInfo.systemUptime
                let key = group.first?.id ?? source.id
                guard now - (lastLinkedPageTimes[key] ?? 0) > 0.16 else { return }
                lastLinkedPageTimes[key] = now
            }
        }
        if action.fromWheel && applicationGroup && !action.page {
            let now = ProcessInfo.processInfo.systemUptime
            let key = group.first?.id ?? source.id
            guard now - (lastLinkedPageTimes[key] ?? 0) > 0.04 else { return }
            lastLinkedPageTimes[key] = now
            action.amount = action.amount < 0 ? -1 : 1
        }
        let pageLines = group.map { max(1, $0.terminal.getTerminal().rows - 1) }.min() ?? 1
        if group.allSatisfy({ !$0.terminal.applicationHandlesScroll }) {
            let before = source.terminal.getTerminal().getTopVisibleRow()
            source.terminal.performScroll(action, pageLines: pageLines)
            let delta = source.terminal.getTerminal().getTopVisibleRow() - before
            for session in group where session.id != source.id { session.terminal.performScroll(ScrollRequest(amount: delta)) }
        } else {
            for session in group { session.terminal.performScroll(action, pageLines: pageLines) }
        }
    }
    func handleScrollbar(from source: Session, delta: Int) {
        guard linkedScrollIDs.contains(source.id), linkedVisibleSessions.count >= 2 else { return }
        // A scrollback thumb has no meaningful file position inside an editor.
        for session in linkedVisibleSessions where session.id != source.id && !session.terminal.applicationHandlesScroll {
            session.terminal.performScroll(ScrollRequest(amount: delta))
        }
    }
}

struct LinkedScrollMenu: View {
    @ObservedObject var store: Store
    @Environment(\.terminalTheme) private var theme
    private var green: SwiftUI.Color { theme.accentColor }
    var body: some View {
                Menu {
                    Button("Propojit všechny viditelné panely") { store.linkedScrollIDs = Set(store.visibleIDs) }
                    ForEach(Array(store.visibleSessions.enumerated()), id: \.element.id) { index, session in
                        Toggle("\(index + 1). \(session.displayName)", isOn: Binding(get: { store.linkedScrollIDs.contains(session.id) }, set: { enabled in
                            if enabled { store.linkedScrollIDs.insert(session.id) } else { store.linkedScrollIDs.remove(session.id) }
                        }))
                    }
                    Divider()
                    Button("Společně o stránku nahoru") { if let source = store.active { store.handleScroll(from: source, request: ScrollRequest(amount: -1, page: true)) } }
                    Button("Společně o stránku dolů") { if let source = store.active { store.handleScroll(from: source, request: ScrollRequest(amount: 1, page: true)) } }
                    Divider()
                    Button("Odpojit všechny panely") { store.linkedScrollIDs.removeAll() }
                } label: {
                    Image(systemName: store.linkedVisibleSessions.count >= 2 ? "link.circle.fill" : "link")
                        .foregroundStyle(store.linkedVisibleSessions.count >= 2 ? green : theme.foregroundColor)
                }.help("Společné posouvání · vyber alespoň dva panely").disabled(store.visibleIDs.count < 2)
    }
}
