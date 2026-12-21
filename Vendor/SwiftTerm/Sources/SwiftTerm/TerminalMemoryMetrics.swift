#if os(macOS)
import Foundation
import ObjectiveC

extension Terminal {
    /// A constant-time estimate of buffer-owned allocations, not process RSS.
    /// Allocator overhead, images, renderer/font caches and shared objects are
    /// deliberately excluded rather than attributed to a session incorrectly.
    @_spi(TermichDiagnostics)
    public var memoryUsageMetrics: (retainedRows: Int, residentRows: Int, diskBytes: UInt64, estimatedCellBytes: UInt64, estimatedIndexBytes: UInt64, pagingAvailable: Bool) {
        var rows = 0, resident = 0
        var disk: UInt64 = 0, cells: UInt64 = 0, index: UInt64 = 0
        var available = true
        for buffer in [normalBuffer, altBuffer] {
            let m = buffer.lines.memoryCounts
            rows += m.rows; resident += m.resident; disk += m.disk
            cells += UInt64(m.resident) * UInt64(max(1, buffer.cols)) * UInt64(MemoryLayout<CharData>.stride)
            index += UInt64(m.indexSlots) * UInt64(MemoryLayout<BufferLine?>.stride)
                + UInt64(m.rows) * UInt64(class_getInstanceSize(BufferLine.self))
                + UInt64(m.cold) * UInt64(class_getInstanceSize(ScrollbackStorage.Row.self))
                + UInt64(m.cached) * UInt64(class_getInstanceSize(ScrollbackStorage.Entry.self))
            available = available && m.pagingAvailable
        }
        return (rows, resident, disk, cells, index, available)
    }
}
#endif
