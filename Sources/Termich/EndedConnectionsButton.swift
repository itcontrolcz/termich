import SwiftUI

struct EndedConnectionsButton: View {
    @ObservedObject var store: Store
    var body: some View {
        if store.endedSessionCount > 0 {
            Button { store.closeEndedSessions() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "xmark.circle")
                    Text(String(format: tr("Close all ended connections (%d)"), store.endedSessionCount))
                    Spacer(minLength: 0)
                }.frame(minHeight: 24).contentShape(Rectangle())
            }.buttonStyle(.plain).font(.caption).padding(.horizontal, 12)
                .help(tr("Remove ended sessions from this list without closing running connections."))
        }
    }
}
