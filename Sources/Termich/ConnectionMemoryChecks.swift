import AppKit
@_spi(TermichDiagnostics) import SwiftTerm

func runConnectionMemoryChecks() -> Never {
    _ = NSApplication.shared
    var failures = 0
    func check(_ ok: Bool, _ label: String) { print("\(ok ? "PASS" : "FAIL") \(label)"); if !ok { failures += 1 } }
    let small = Session(Connection(kind: "ssh", target: "small.example.test"))
    let large = Session(Connection(kind: "ssh", target: "large.example.test"))
    large.title = "root@large.example.test:/var/log"
    let t = large.terminal.getTerminal()
    for batch in 0..<100 {
        large.terminal.feed(text: (0..<200).map { "MEMORY_FIXTURE_\(batch * 200 + $0)\r\n" }.joined())
    }
    let before = t.scrollbackStorageMetrics
    let largeRow = ConnectionMemoryRow(large), smallRow = ConnectionMemoryRow(small)
    check(largeRow.id == large.id && largeRow.name == "large.example.test" && largeRow.summary.contains("root@large.example.test"), "Memory rows identify the right connection and retain its full identity in the tooltip")
    check(largeRow.retainedRows >= 20_000 && largeRow.estimatedIndex > smallRow.estimatedIndex && largeRow.estimatedRAM > smallRow.estimatedRAM, "Large output histories rank above quiet connections and include the growing row index")
    check(largeRow.diskBytes == before.diskBytes && largeRow.diskBytes > 0 && largeRow.pagingAvailable, "Disk history is measured separately from the RAM estimate")
    check(largeRow.residentRows <= 768 && largeRow.estimatedCells > 0 && largeRow.estimatedIndex > 0, "The estimate includes both bounded resident cells and row metadata")
    for _ in 0..<1000 { _ = t.memoryUsageMetrics }
    let after = t.scrollbackStorageMetrics
    check(before.residentRows == after.residentRows && before.diskBytes == after.diskBytes, "Repeated measurements do not page in archived cells or change disk storage")
    let ranked = [smallRow, largeRow].sorted(using: [KeyPathComparator(\ConnectionMemoryRow.estimatedRAM, order: .reverse)])
    check(ranked.first?.id == large.id && !large.started && !small.started, "The largest connection is listed first without starting any SSH process")
    if let process = ApplicationMemory.snapshot() {
        check(process.current > 0 && process.peak >= process.current, "Application footprint and lifetime peak are measured from this process")
    } else { check(false, "Application footprint is available") }
    check(!ApplicationMemory.size(largeRow.estimatedRAM).isEmpty, "Memory values are formatted as readable byte sizes")
    exit(failures == 0 ? 0 : 1)
}
