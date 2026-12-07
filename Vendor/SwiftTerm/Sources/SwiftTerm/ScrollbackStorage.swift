import Foundation

/// Private, session-only backing for terminal cells. The on-disk representation is
/// native CharData (only integer fields and value enums), read by this process only.
/// This is deliberately not a portable file format or persistent command history.
internal final class ScrollbackStorage {
    final class Row {
        let store: ScrollbackStorage
        var offset: UInt64?
        var length = 0
        init(store: ScrollbackStorage) { self.store = store }
        deinit { store.cached.removeValue(forKey: ObjectIdentifier(self)) }
    }
    final class Entry {
        weak var row: Row?
        var cells: [CharData]
        var dirty = true
        var accessed: UInt64 = 0
        init(row: Row, cells: [CharData]) { self.row = row; self.cells = cells }
    }
    private var file: FileHandle?
    private var url: URL?
    private var cached: [ObjectIdentifier: Entry] = [:]
    private var clock: UInt64 = 0
    private(set) var diskBytes: UInt64 = 0
    var residentCount: Int { cached.count }
    private var failed = false
    // Cell data is bounded; lightweight row objects remain indexed in memory.
    private let residentRows = 256

    init() {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("termich-scrollback-\(UUID().uuidString)")
        if FileManager.default.createFile(atPath: path.path, contents: nil, attributes: [.posixPermissions: 0o600]) {
            do {
                file = try FileHandle(forUpdating: path)
                // Unlink immediately: no named terminal transcript survives a crash.
                try FileManager.default.removeItem(at: path)
            } catch { failed = true; url = path }
        } else { failed = true }
        if failed { reportFailure() }
    }
    deinit { try? file?.close(); if let url { try? FileManager.default.removeItem(at: url) } }

    func insert(_ cells: [CharData]) -> Row {
        let row = Row(store: self)
        cached[ObjectIdentifier(row)] = Entry(row: row, cells: cells)
        _ = entry(row)
        return row
    }

    func entry(_ row: Row) -> Entry {
        let key = ObjectIdentifier(row)
        clock &+= 1
        if let result = cached[key] { result.accessed = clock; return result }
        var cells = Array(repeating: CharData.Null, count: row.length / MemoryLayout<CharData>.stride)
        do {
            guard let file, let offset = row.offset else { throw CocoaError(.fileReadUnknown) }
            try file.seek(toOffset: offset)
            let bytes = try file.read(upToCount: row.length) ?? Data()
            guard bytes.count == row.length else { throw CocoaError(.fileReadCorruptFile) }
            _ = cells.withUnsafeMutableBytes { destination in bytes.copyBytes(to: destination) }
        } catch {
            // Never silently replace retained text with blank lines.
            fatalError("Unable to read terminal scrollback: \(error)")
        }
        let result = Entry(row: row, cells: cells)
        result.dirty = false
        result.accessed = clock
        cached[key] = result
        evict(except: key)
        return result
    }

    func maintain() { evict(except: nil) }

    private func evict(except protected: ObjectIdentifier?) {
        guard !failed else { return }
        while cached.count > residentRows {
            guard let victim = cached.filter({ $0.key != protected }).min(by: { $0.value.accessed < $1.value.accessed }) else { return }
            let value = victim.value
            if let row = value.row, value.dirty {
                do {
                    guard let file else { throw CocoaError(.fileWriteUnknown) }
                    // Reuse a row's existing slot when its width has not grown.
                    let length = value.cells.count * MemoryLayout<CharData>.stride
                    let offset: UInt64
                    if let existing = row.offset, length <= row.length { offset = existing }
                    else { offset = try file.seekToEnd() }
                    try file.seek(toOffset: offset)
                    try value.cells.withUnsafeBytes { try file.write(contentsOf: $0) }
                    diskBytes = max(diskBytes, offset + UInt64(length))
                    row.offset = offset
                    row.length = length
                } catch {
                    // Keep all cells in RAM if storage fills; never trim history.
                    failed = true
                    reportFailure()
                    return
                }
            }
            cached.removeValue(forKey: victim.key)
        }
    }
    private func reportFailure() {
        fputs("Termich: scrollback disk storage unavailable; retaining history in memory.\n", stderr)
    }
}
