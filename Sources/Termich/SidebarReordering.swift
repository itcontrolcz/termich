import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension Store {
    /// Reorders the same live sessions; pane selection and PTYs are untouched.
    @discardableResult func moveSession(_ id: UUID, relativeTo target: UUID, after: Bool) -> Bool {
        guard id != target, let source = sessions.firstIndex(where: { $0.id == id }),
              sessions.contains(where: { $0.id == target }) else { return false }
        var ordered = sessions
        let session = ordered.remove(at: source)
        let destination = ordered.firstIndex(where: { $0.id == target })! + (after ? 1 : 0)
        ordered.insert(session, at: destination)
        guard ordered.map(\.id) != sessions.map(\.id) else { return false }
        sessions = ordered
        return true
    }
}

final class SidebarSessionDrag: ObservableObject {
    static let type = UTType(exportedAs: "cz.itcontrol.termich.open-session")
    @Published var source: UUID?
    @Published var target: UUID?
    @Published var after = false
    func begin(_ id: UUID) -> NSItemProvider {
        source = id; target = nil
        let provider = NSItemProvider()
        let data = Data(id.uuidString.utf8)
        provider.registerDataRepresentation(forTypeIdentifier: Self.type.identifier, visibility: .ownProcess) { completion in
            completion(data, nil); return nil
        }
        return provider
    }
    func clear() { source = nil; target = nil }
}

struct SidebarSessionDrop: DropDelegate {
    let store: Store
    let row: UUID
    let drag: SidebarSessionDrag
    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [SidebarSessionDrag.type])
            && drag.source.map { id in store.sessions.contains { $0.id == id } } == true
    }
    func dropEntered(info: DropInfo) { update(info) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard validateDrop(info: info) else { return DropProposal(operation: .forbidden) }
        update(info); return DropProposal(operation: .move)
    }
    private func update(_ info: DropInfo) {
        guard validateDrop(info: info), drag.source != row else { drag.target = nil; return }
        drag.after = info.location.y >= 22 // SessionRow is 44 points high.
        drag.target = row
    }
    func dropExited(info: DropInfo) { if drag.target == row { drag.target = nil } }
    func performDrop(info: DropInfo) -> Bool {
        guard validateDrop(info: info), let source = drag.source else { return false }
        let after = info.location.y >= 22
        drag.clear()
        _ = store.moveSession(source, relativeTo: row, after: after)
        return true
    }
}
