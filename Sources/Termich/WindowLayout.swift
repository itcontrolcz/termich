import SwiftUI
import AppKit

/// Geometry determines both widths, avoiding NSSplitView's retained one-pane size.
struct TerminalSplit: View {
    @Environment(\.applicationTheme) private var theme
    private var green: SwiftUI.Color { theme.accentColor }
    @ObservedObject var store: Store
    @ViewState private var ratio: CGFloat = 0.5
    @ViewState private var dragOrigin: CGFloat?
    private func constrained(_ value: CGFloat, width: CGFloat) -> CGFloat {
        let minimum = min(200 / max(width, 1), 0.5)
        return min(max(value, minimum), 1 - minimum)
    }
    var body: some View {
        GeometryReader { geometry in
            if store.visibleIDs.count > 2 {
                let columns = store.visibleIDs.count == 4 ? 2 : 3
                let rows = store.visibleIDs.count == 4 ? 2 : 1
                let width = max(0, (geometry.size.width - CGFloat(columns - 1) * 5) / CGFloat(columns))
                let height = max(0, (geometry.size.height - CGFloat(rows - 1) * 5) / CGFloat(rows))
                VStack(spacing: 5) {
                    ForEach(0..<rows, id: \.self) { row in
                        HStack(spacing: 5) {
                            ForEach(Array(store.visibleSessions.dropFirst(row * columns).prefix(columns))) { session in
                                TerminalPane(session: session, focused: store.activeID == session.id, focus: { store.select(session.id) }, linked: store.linkedScrollIDs.contains(session.id), toggleLink: { store.toggleScrollLink(session.id) })
                                    .frame(width: width, height: height).clipped().id(session.id)
                            }
                        }
                    }
                }.background(green.opacity(0.12))
            } else if let primary = store.primarySession {
                let secondary = store.secondarySession
                let available = max(0, geometry.size.width - (secondary == nil ? 0 : 5))
                let leftWidth = secondary == nil ? available : available * constrained(ratio, width: available)
                HStack(spacing: 0) {
                    TerminalPane(session: primary, focused: !store.focusedRight, focus: { store.select(primary.id) }, linked: store.linkedScrollIDs.contains(primary.id), toggleLink: { store.toggleScrollLink(primary.id) })
                        .frame(width: leftWidth, height: geometry.size.height).clipped().id(primary.id)
                    if let secondary {
                        Rectangle().fill(green.opacity(0.18)).frame(width: 5, height: geometry.size.height)
                            .contentShape(Rectangle())
                            .onHover { inside in if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() } }
                            .gesture(DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    if dragOrigin == nil { dragOrigin = ratio }
                                    ratio = constrained((dragOrigin ?? 0.5) + value.translation.width / max(available, 1), width: available)
                                }.onEnded { _ in dragOrigin = nil })
                            .onTapGesture(count: 2) { ratio = 0.5 }
                            .accessibilityLabel("Předěl terminálů; dvojklik rozdělí na poloviny")
                            .accessibilityAdjustableAction { direction in
                                switch direction {
                                case .increment: ratio = constrained(ratio + 0.05, width: available)
                                case .decrement: ratio = constrained(ratio - 0.05, width: available)
                                @unknown default: break
                                }
                            }
                        TerminalPane(session: secondary, focused: store.focusedRight, focus: { store.select(secondary.id) }, linked: store.linkedScrollIDs.contains(secondary.id), toggleLink: { store.toggleScrollLink(secondary.id) })
                            .frame(width: max(0, available - leftWidth), height: geometry.size.height).clipped().id(secondary.id)
                    }
                }
            }
        }
        .onChange(of: store.secondary != nil) { _ in ratio = 0.5; dragOrigin = nil }
    }
}
