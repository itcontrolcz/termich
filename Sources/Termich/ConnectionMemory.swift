import AppKit
import SwiftUI
import Darwin
@_spi(TermichDiagnostics) import SwiftTerm

struct ConnectionMemoryRow: Identifiable {
    let id: UUID
    let name: String
    let detail: String
    let summary: String
    let retainedRows: Int
    let residentRows: Int
    let diskBytes: UInt64
    let estimatedCells: UInt64
    let estimatedIndex: UInt64
    let pagingAvailable: Bool
    var estimatedRAM: UInt64 { estimatedCells + estimatedIndex }
    init(_ session: Session) {
        let metrics = session.terminal.getTerminal().memoryUsageMetrics
        id = session.id; name = session.sidebarName; detail = session.displayDetail; summary = session.displaySummary
        retainedRows = metrics.retainedRows; residentRows = metrics.residentRows
        diskBytes = metrics.diskBytes; estimatedCells = metrics.estimatedCellBytes
        estimatedIndex = metrics.estimatedIndexBytes; pagingAvailable = metrics.pagingAvailable
    }
}

enum ApplicationMemory {
    static func snapshot() -> (current: UInt64, peak: UInt64)? {
        var usage = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0)
            }
        }
        guard result == 0 else { return nil }
        return (usage.ri_phys_footprint, usage.ri_lifetime_max_phys_footprint)
    }
    static func size(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .memory)
    }
}

struct ConnectionMemoryView: View {
    @ObservedObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ViewState private var rows: [ConnectionMemoryRow] = []
    @ViewState private var process: (current: UInt64, peak: UInt64)?
    @ViewState private var automatic = true
    @ViewState private var sortOrder = [KeyPathComparator(\ConnectionMemoryRow.estimatedRAM, order: .reverse)]
    private func refresh() {
        rows = store.sessions.map(ConnectionMemoryRow.init).sorted(using: sortOrder)
        process = ApplicationMemory.snapshot()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(tr("Connection memory usage")).font(.headline)
                Spacer()
                Toggle(tr("Refresh automatically"), isOn: $automatic).toggleStyle(.checkbox)
                Button(tr("Refresh")) { refresh() }
                Button(tr("Close")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            HStack(spacing: 24) {
                VStack(alignment: .leading) {
                    Text(tr("Application RAM")).font(.caption).foregroundStyle(.secondary)
                    Text(process.map { ApplicationMemory.size($0.current) } ?? "—").font(.title2).monospacedDigit()
                }
                VStack(alignment: .leading) {
                    Text(tr("Peak since launch")).font(.caption).foregroundStyle(.secondary)
                    Text(process.map { ApplicationMemory.size($0.peak) } ?? "—").font(.title2).monospacedDigit()
                }
                VStack(alignment: .leading) {
                    Text(tr("History on disk")).font(.caption).foregroundStyle(.secondary)
                    Text(ApplicationMemory.size(rows.reduce(0) { $0 + $1.diskBytes })).font(.title2).monospacedDigit()
                }
            }
            Table(rows, sortOrder: $sortOrder) {
                TableColumn(tr("Connection"), value: \.name) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.name).fontWeight(.medium)
                        Text(row.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        if !row.pagingAvailable {
                            Label(tr("History retained in RAM"), systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                        }
                    }.help(row.summary).padding(.vertical, 3)
                }.width(min: 190, ideal: 250)
                TableColumn(tr("Buffer RAM ≈"), value: \.estimatedRAM) { row in
                    Text(ApplicationMemory.size(row.estimatedRAM)).monospacedDigit()
                }.width(min: 115, ideal: 130)
                TableColumn(tr("Row index ≈"), value: \.estimatedIndex) { row in
                    Text(ApplicationMemory.size(row.estimatedIndex)).monospacedDigit()
                }.width(min: 105, ideal: 115)
                TableColumn(tr("History on disk"), value: \.diskBytes) { row in
                    Text(ApplicationMemory.size(row.diskBytes)).monospacedDigit()
                }.width(min: 110, ideal: 125)
                TableColumn(tr("Retained rows"), value: \.retainedRows) { row in
                    Text(row.retainedRows, format: .number).monospacedDigit()
                }.width(min: 110, ideal: 125)
            }
            Text(tr("Buffer RAM is an estimate of terminal cells and the row index. The index is included in Buffer RAM. Images, rendering, fonts and shared application memory are not assigned to connections; the estimates do not add up to application RAM."))
                .font(.caption).foregroundStyle(.secondary)
            Text(tr("Disk history contains internal terminal data, not just plain text. This overview reads counters only and refreshes every two seconds while open and active."))
                .font(.caption).foregroundStyle(.secondary)
        }.padding(20).frame(minWidth: 850, idealWidth: 980, minHeight: 420, idealHeight: 540)
            .task {
                refresh()
                while !Task.isCancelled {
                    do { try await Task.sleep(nanoseconds: 2_000_000_000) } catch { break }
                    guard !Task.isCancelled else { break }
                    if automatic && store.showConnectionMemory && NSApp.isActive { refresh() }
                }
            }
            .onChange(of: sortOrder) { _ in rows.sort(using: sortOrder) }
    }
}
