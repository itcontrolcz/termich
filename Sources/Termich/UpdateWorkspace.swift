import Foundation

/// Stores connection identities and layout only. Never saves terminal input, credentials or commands.
struct UpdateWorkspace: Codable, Equatable {
    struct Entry: Codable, Equatable {
        let connection: Connection
        let directory: String?
    }
    let sourceBuild: String
    let targetBuild: String
    let entries: [Entry]
    let panes: [Int]
    let focus: Int?
    let linked: [Int]

    func valid(for build: String) -> Bool {
        sourceBuild != build && targetBuild == build && entries.count <= 100 && !entries.isEmpty
            && !panes.isEmpty && panes.count <= 4 && Set(panes).count == panes.count
            && panes.allSatisfy { entries.indices.contains($0) }
            && (focus == nil || panes.contains(focus!))
            && Set(linked).isSubset(of: Set(panes))
            && entries.allSatisfy { entry in
                let c = entry.connection
                return (c.kind == "ssh" || c.kind == "shell") && !c.target.isEmpty && c.target.utf8.count <= 4096
                    && !c.target.contains(where: { $0.isNewline || $0 == "\0" })
                    && (c.kind != "shell" || c.target.hasPrefix("/"))
            }
    }
}

extension Store {
    var updateWorkspaceURL: URL { historyURL.deletingLastPathComponent().appendingPathComponent("update-workspace.json") }
    func saveUpdateWorkspace(source: String, target: String) throws {
        let live = sessions.filter { !$0.ended }
        func index(_ id: UUID) -> Int? { live.firstIndex { $0.id == id } }
        let snapshot = UpdateWorkspace(sourceBuild: source, targetBuild: target,
            entries: live.map { .init(connection: $0.connection, directory: $0.workingDirectory) },
            panes: visibleIDs.compactMap(index), focus: activeID.flatMap(index),
            linked: linkedScrollIDs.compactMap(index).sorted())
        let url = updateWorkspaceURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    func discardUpdateWorkspace() { try? FileManager.default.removeItem(at: updateWorkspaceURL) }
    @discardableResult func restoreUpdateWorkspace(build: String) -> Bool {
        let url = updateWorkspaceURL
        guard let data = try? Data(contentsOf: url) else { return false }
        // Consume once, including malformed/stale snapshots; never replay saved commands.
        discardUpdateWorkspace()
        guard data.count <= 1_000_000, let saved = try? JSONDecoder().decode(UpdateWorkspace.self, from: data), saved.valid(for: build) else { return false }
        let connections = saved.entries.map { entry -> Connection in
            if entry.connection.kind == "shell", !FileManager.default.isExecutableFile(atPath: entry.connection.target) {
                return Connection(kind: "shell", target: defaultShell)
            }
            return entry.connection
        }
        for (index, c) in connections.enumerated() {
            open(c)
            if c.kind == "shell", let path = saved.entries[index].directory,
               FileManager.default.fileExists(atPath: path) { sessions.last?.workingDirectory = path }
        }
        let ids = sessions.map(\.id)
        selected = ids[saved.panes[0]]
        secondary = saved.panes.count > 1 ? ids[saved.panes[1]] : nil
        additionalPanes = saved.panes.dropFirst(2).map { ids[$0] }
        linkedScrollIDs = Set(saved.linked.map { ids[$0] })
        if let focus = saved.focus { self.focus(ids[focus]) }
        return true
    }
}
