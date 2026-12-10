#if os(macOS)
import Foundation

/// A selection over successive viewports of a read-only navigation gesture.
/// The application still owns scrolling. We retain only rows actually observed,
/// and accept a movement only when the overlapping screen rows agree exactly.
final class AlternateSelectionCapture {
    struct Row: Equatable {
        let cells: [Character?]
        init(_ line: BufferLine, columns: Int) {
            cells = (0..<columns).map { col in
                let cell = line[col]
                return cell.width == 0 ? nil : (cell.code == 0 ? " " : cell.getCharacter())
            }
        }
        func text(from: Int = 0, to: Int? = nil) -> String {
            var value = String(cells[min(max(from, 0), cells.count)..<min(max(to ?? cells.count, from), cells.count)].compactMap { $0 })
            while value.last == " " { value.removeLast() }
            return value
        }
    }
    let rows: Range<Int>
    private(set) var offset = 0
    private(set) var hasScrolled = false
    private var screen: [Row]
    private var saved: [Int: Row] = [:]
    let anchor: Position
    private(set) var endpoint: Position
    private(set) var pendingDirection = 0
    private var requestedAt: TimeInterval = 0
    private var outputAt: TimeInterval = 0
    private var outputGeneration = 0
    private var requestedGeneration = 0

    init(rows: Range<Int>, screen: [Row], anchor: Position) {
        self.rows = rows; self.screen = screen
        self.anchor = Position(col: anchor.col, row: anchor.row - rows.lowerBound)
        endpoint = self.anchor
        for (index, row) in screen.enumerated() { saved[index] = row }
    }
    func extend(to point: Position) {
        endpoint = Position(col: point.col, row: min(max(point.row, rows.lowerBound), rows.upperBound - 1) - rows.lowerBound + offset)
    }
    func receivedOutput() { outputGeneration += 1; outputAt = ProcessInfo.processInfo.systemUptime }
    func request(_ direction: Int) {
        pendingDirection = direction
        requestedAt = ProcessInfo.processInfo.systemUptime
        requestedGeneration = outputGeneration
    }
    enum Update { case waiting, moved, stopped }
    func update(screen next: [Row]) -> Update {
        guard pendingDirection != 0 else { return .moved }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - requestedAt < 2 else { pendingDirection = 0; return .stopped }
        guard outputGeneration > requestedGeneration, now - outputAt >= 0.015,
              next != screen, next.count == screen.count, next.count > 2 else { return .waiting }
        let oldOverlap = pendingDirection > 0 ? Array(screen.dropFirst()) : Array(screen.dropLast())
        let newOverlap = pendingDirection > 0 ? Array(next.dropLast()) : Array(next.dropFirst())
        guard oldOverlap == newOverlap else { return .waiting }
        offset += pendingDirection
        screen = next
        for (index, row) in next.enumerated() { saved[offset + index] = row }
        pendingDirection = 0
        hasScrolled = true
        return .moved
    }
    func visibleSelection(columns: Int) -> (Position, Position) {
        let before = Position.compare(anchor, endpoint) != .after
        func project(_ point: Position) -> Position {
            let row = point.row - offset + rows.lowerBound
            if row < rows.lowerBound { return Position(col: 0, row: rows.lowerBound) }
            if row >= rows.upperBound { return Position(col: columns - 1, row: rows.upperBound - 1) }
            return Position(col: min(point.col, columns - 1), row: row)
        }
        return (project(before ? anchor : endpoint), project(before ? endpoint : anchor))
    }
    var text: String? {
        guard hasScrolled else { return nil }
        let before = Position.compare(anchor, endpoint) != .after
        let first = before ? anchor : endpoint, last = before ? endpoint : anchor
        var result: [String] = []
        for index in first.row...last.row {
            guard let row = saved[index] else { return nil }
            result.append(row.text(from: index == first.row ? first.col : 0, to: index == last.row ? last.col : nil))
        }
        return result.joined(separator: "\n")
    }
}

public enum AlternateSelectionNavigation { case mcEditor, mcViewer }
#endif
