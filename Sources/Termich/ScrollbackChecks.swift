import AppKit
@_spi(TermichDiagnostics) import SwiftTerm

func checkUnlimitedScrollback(check: (Bool, String) -> Void) {
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
    let terminal = view.getTerminal()
    let total = 20_000
    for start in stride(from: 1, through: total, by: 200) {
        view.feed(text: (start...min(total, start + 199)).map { "RETAINED_\($0)\r\n" }.joined())
    }
    func row(_ n: Int) -> String? { terminal.getScrollInvariantLine(row: n)?.translateToString(trimRight: true) }
    check(row(0) == "RETAINED_1" && row(10_000) == "RETAINED_10001" && row(total - 1) == "RETAINED_20000",
          "Unlimited scrollback retains first, middle and last rows of a 20,000-line stream")
    let metrics = terminal.scrollbackStorageMetrics
    check(metrics.residentRows <= 768 && metrics.diskBytes > 1_000_000,
          "Large scrollback pages cell data to disk with a bounded live window and 256 archived cache rows")
    let search = terminal.searchBufferLines(containing: "RETAINED_", resultLimit: 5)
    check(search.total == total && search.lines.count == 5 && search.lines.first == "RETAINED_1",
          "Search scans every retained disk row while keeping only the requested result page")
    let old = terminal.getScrollInvariantLine(row: 0)!
    let original = old[0]
    // Exercise a retained reference after its row was evicted from the cell cache.
    old[0] = original
    view.feed(text: "\u{1b}[31mCOLOUR_é_👨‍👩‍👧‍👦\u{1b}[0m\r\n")
    let colourRow = total
    let cell = terminal.getScrollInvariantLine(row: colourRow)![0]
    let renderedUnicode = row(colourRow)
    view.feed(text: (1...600).map { "AFTER_\($0)\r\n" }.joined())
    check(terminal.getScrollInvariantLine(row: colourRow)![0].attribute == cell.attribute && row(colourRow) == renderedUnicode && renderedUnicode?.contains("é") == true,
          "Disk-paged rows preserve ANSI attributes, Unicode and composed graphemes")
    let copied = terminal.getText(start: Position(col: 0, row: 0), end: Position(col: 10, row: 0))
    check(copied == "RETAINED_1", "Selection can copy the first row after it has been paged to disk")
    terminal.resize(cols: 160, rows: 35)
    terminal.resize(cols: 40, rows: 18)
    check(row(0) == "RETAINED_1" && row(10_000) == "RETAINED_10001",
          "Resizing wider and narrower does not discard old terminal output")
    view.feed(text: "\u{1b}[?1049hMC_SCREEN\u{1b}[?1049l")
    check(row(0) == "RETAINED_1", "Entering and leaving the alternate screen preserves unlimited shell scrollback")
    let wrapped = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
    wrapped.getTerminal().resize(cols: 100, rows: 20)
    let longLine = "WRAPPED_BEGIN_" + String(repeating: "abcdefghij", count: 15) + "_WRAPPED_END"
    wrapped.feed(text: (1...700).map { "BEFORE_\($0)\r\n" }.joined() + longLine + "\r\n")
    wrapped.getTerminal().resize(cols: 35, rows: 20)
    wrapped.getTerminal().resize(cols: 120, rows: 30)
    let flattened = String(decoding: wrapped.getTerminal().getBufferAsData(), as: UTF8.self).filter { !$0.isNewline && $0 != "\0" }
    check(flattened.contains(longLine) && flattened.contains("BEFORE_1"),
          "Disk-backed reflow preserves long wrapped lines while inserting and rearranging rows")
    let exported = String(decoding: terminal.getBufferAsData(), as: UTF8.self)
    check(exported.contains("RETAINED_1\n") && exported.contains("RETAINED_20000\n"),
          "Full output export reads retained rows across disk pages")
}
