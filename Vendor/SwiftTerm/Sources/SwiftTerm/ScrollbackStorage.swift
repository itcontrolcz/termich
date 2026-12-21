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
        deinit { store.remove(self) }
    }
    final class Entry {
        weak var row: Row?
        var cells: [CharData]
        var dirty = true
        weak var previous: Entry?
        var next: Entry?
        init(row: Row, cells: [CharData]) { self.row = row; self.cells = cells }
    }
    private var file: FileHandle?
    private var url: URL?
    private var cached: [ObjectIdentifier: Entry] = [:]
    private var oldest: Entry?
    private var newest: Entry?
    private(set) var diskBytes: UInt64 = 0
    var residentCount: Int { cached.count }
    var pagingAvailable: Bool { !failed && file != nil }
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
        let value = Entry(row: row, cells: cells)
        cached[ObjectIdentifier(row)] = value
        touch(value)
        return row
    }

    func entry(_ row: Row) -> Entry {
        let key = ObjectIdentifier(row)
        if let result = cached[key] { touch(result); return result }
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
        cached[key] = result
        touch(result)
        evict(except: key)
        return result
    }

    private func unlink(_ entry: Entry) {
        if let previous = entry.previous { previous.next = entry.next }
        else if oldest === entry { oldest = entry.next }
        if let next = entry.next { next.previous = entry.previous }
        else if newest === entry { newest = entry.previous }
        entry.previous = nil
        entry.next = nil
    }
    private func touch(_ entry: Entry) {
        guard newest !== entry else { return }
        unlink(entry)
        entry.previous = newest
        newest?.next = entry
        newest = entry
        if oldest == nil { oldest = entry }
    }
    private func remove(_ row: Row) {
        if let entry = cached.removeValue(forKey: ObjectIdentifier(row)) { unlink(entry) }
    }

    func maintain() { evict(except: nil) }

    private func evict(except protected: ObjectIdentifier?) {
        guard !failed else { return }
        while cached.count > residentRows {
            guard let value = oldest, let owner = value.row else { return }
            let key = ObjectIdentifier(owner)
            guard key != protected else { return }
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
            cached.removeValue(forKey: key)
            unlink(value)
        }
    }
    private func reportFailure() {
        fputs("Termich: scrollback disk storage unavailable; retaining history in memory.\n", stderr)
    }
}
