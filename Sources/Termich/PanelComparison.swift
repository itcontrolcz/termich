import AppKit
import SwiftUI
@_spi(TermichInput) import SwiftTerm

struct ComparisonLine: Equatable {
    var text: String
    var screenRows: [Int]
}
struct ComparisonSnapshot: Equatable {
    var lines: [ComparisonLine]
    var cols: Int
    var rows: Int
    var top: Int
    static func capture(_ view: TerminalSurface) -> ComparisonSnapshot? {
        let t = view.getTerminal()
        guard t.rows <= 600, t.cols <= 2000 else { return nil }
        // MC's status line and function-key footer are chrome, not file contents.
        let footer = t.getLine(row: t.rows - 1)?.translateToString(trimRight: true) ?? ""
        let mc = footer.range(of: #"1\s*Help\s+2\s*(?:UnWrap|Unwrap|Wrap|Un~ap).*3\s*Quit|1\s*Help.*3\s*Mark.*10\s*Quit"#, options: .regularExpression) != nil
        let bounds = mc ? 1..<(t.rows - 1) : 0..<t.rows
        var lines: [ComparisonLine] = []
        for row in bounds {
            guard let line = t.getLine(row: row) else { continue }
            var text = ""
            var end = t.cols
            while end > 0 && line[end - 1].getCharacter() == "\0" { end -= 1 }
            for col in 0..<end where line[col].width != 0 {
                let c = line[col].getCharacter()
                text.append(c == "\0" ? " " : c)
            }
            // Right padding belongs to the terminal cell grid, not the file.
            if t.getLine(row: row + 1)?.isSoftWrapped != true {
                while text.last == " " { text.removeLast() }
            }
            if line.isSoftWrapped && !lines.isEmpty {
                lines[lines.count - 1].text += text
                lines[lines.count - 1].screenRows.append(row)
            } else { lines.append(.init(text: text, screenRows: [row])) }
        }
        while lines.last?.text.isEmpty == true { lines.removeLast() }
        return .init(lines: lines, cols: t.cols, rows: t.rows, top: t.getTopVisibleRow())
    }
}

enum ComparisonKind: Equatable { case same, changed, leftOnly, rightOnly }
struct ComparisonResult {
    var left: [Int: ComparisonKind] = [:]
    var right: [Int: ComparisonKind] = [:]
    var matches = 0
    var differences = 0
}

enum ContentComparison {
    static func compare(_ a: [ComparisonLine], _ b: [ComparisonLine], ignoreWhitespace: Bool) -> ComparisonResult {
        func key(_ line: ComparisonLine) -> String {
            ignoreWhitespace ? String(line.text.filter { !$0.isWhitespace }) : line.text
        }
        let left = a.map(key), right = b.map(key)
        let n = left.count, m = right.count, width = m + 1
        var table = [UInt16](repeating: 0, count: (n + 1) * width)
        if n > 0 && m > 0 {
            for i in (0..<n).reversed() {
                for j in (0..<m).reversed() {
                    table[i * width + j] = left[i] == right[j]
                        ? table[(i + 1) * width + j + 1] + 1
                        : max(table[(i + 1) * width + j], table[i * width + j + 1])
                }
            }
        }
        var result = ComparisonResult(), i = 0, j = 0
        var removed: [Int] = [], inserted: [Int] = []
        func markLeft(_ index: Int, _ kind: ComparisonKind) { for row in a[index].screenRows { result.left[row] = kind } }
        func markRight(_ index: Int, _ kind: ComparisonKind) { for row in b[index].screenRows { result.right[row] = kind } }
        func flush() {
            var pairs: [(Int, Int)] = []
            // Pair related edited lines inside a hunk; an inserted comment must
            // not steal the counterpart of a changed configuration directive.
            if !removed.isEmpty && !inserted.isEmpty && removed.count * inserted.count <= 40_000 {
                let columns = inserted.count + 1
                var scores = [Int](repeating: 0, count: (removed.count + 1) * columns)
                func similarity(_ li: Int, _ ri: Int) -> Int {
                    var prefix = 0, suffix = 0
                    for (x,y) in zip(left[li].utf8, right[ri].utf8) { if x != y || prefix == 64 { break }; prefix += 1 }
                    for (x,y) in zip(left[li].utf8.reversed(), right[ri].utf8.reversed()) { if x != y || suffix == 32 { break }; suffix += 1 }
                    return 1 + prefix + suffix
                }
                for x in removed.indices.reversed() {
                    for y in inserted.indices.reversed() {
                        scores[x * columns + y] = max(scores[(x + 1) * columns + y], scores[x * columns + y + 1], similarity(removed[x], inserted[y]) + scores[(x + 1) * columns + y + 1])
                    }
                }
                var x = 0, y = 0
                while x < removed.count && y < inserted.count {
                    if scores[x * columns + y] == similarity(removed[x], inserted[y]) + scores[(x + 1) * columns + y + 1] {
                        pairs.append((removed[x], inserted[y])); x += 1; y += 1
                    } else if scores[(x + 1) * columns + y] >= scores[x * columns + y + 1] { x += 1 }
                    else { y += 1 }
                }
            } else { pairs = Array(zip(removed, inserted)) }
            let pairedLeft = Set(pairs.map { $0.0 }), pairedRight = Set(pairs.map { $0.1 })
            for li in removed { markLeft(li, pairedLeft.contains(li) ? .changed : .leftOnly) }
            for ri in inserted { markRight(ri, pairedRight.contains(ri) ? .changed : .rightOnly) }
            result.differences += removed.count + inserted.count - pairs.count
            removed = []; inserted = []
        }
        while i < n || j < m {
            if i < n && j < m && left[i] == right[j] {
                flush(); markLeft(i, .same); markRight(j, .same); result.matches += 1
                i += 1; j += 1
            } else if i < n && (j == m || table[(i + 1) * width + j] >= table[i * width + j + 1]) {
                removed.append(i); i += 1
            } else { inserted.append(j); j += 1 }
        }
        flush()
        return result
    }
}

final class PanelComparison: ObservableObject {
    weak var store: Store?
    @Published private(set) var active = false
    @Published private(set) var matches = 0
    @Published private(set) var differences = 0
    @Published private(set) var message = ""
    @Published var ignoreWhitespace = false { didSet { invalidate() } }
    private var highlighted: [TerminalSurface] = []
    private var lastInputs: (ComparisonSnapshot, ComparisonSnapshot, Bool)?
    private var lastIDs: [UUID] = []
    private var computing = false
    private var queued = false
    private var revision = UUID()
    private let queue = DispatchQueue(label: "cz.itcontrol.termich.comparison", qos: .userInitiated)
    func toggle() { if active { stop() } else { active = true; invalidate() } }
    func stop() {
        active = false; revision = UUID(); queued = false; message = ""; lastInputs = nil; lastIDs = []
        highlighted.forEach { $0.comparisonStyles = [:] }; highlighted = []
    }
    func invalidate() {
        guard active else { return }
        revision = UUID()
        guard !queued && !computing else { return }
        queued = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.refresh() }
    }
    private func refresh() {
        queued = false
        guard active, !computing, let store else { return }
        let sessions = store.visibleSessions
        guard sessions.count == 2, store.visibleIDs.count == 2, !store.showCommandHistory else { stop(); return }
        guard let a = ComparisonSnapshot.capture(sessions[0].terminal), let b = ComparisonSnapshot.capture(sessions[1].terminal) else {
            highlighted.forEach { $0.comparisonStyles = [:] }
            lastInputs = nil
            message = "Too many visible rows to compare. Reduce the window size."
            return
        }
        let token = revision, ids = sessions.map(\.id), ignore = ignoreWhitespace
        if lastIDs == ids, let previous = lastInputs, previous.0 == a, previous.1 == b, previous.2 == ignore { return }
        computing = true
        queue.async { [weak self] in
            let result = ContentComparison.compare(a.lines, b.lines, ignoreWhitespace: ignore)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.computing = false
                guard self.active else { return }
                guard self.revision == token, let store = self.store, store.visibleIDs == ids else { self.invalidate(); return }
                self.highlighted.forEach { $0.comparisonStyles = [:] }
                self.highlighted = sessions.map(\.terminal)
                self.lastInputs = (a, b, ignore); self.lastIDs = ids
                self.matches = result.matches; self.differences = result.differences; self.message = ""
                self.highlighted[0].comparisonStyles = result.left.filter { $0.value != .same }.mapValues(Self.style)
                self.highlighted[1].comparisonStyles = result.right.filter { $0.value != .same }.mapValues(Self.style)
            }
        }
    }
    static func style(_ kind: ComparisonKind) -> (foreground: NSColor, background: NSColor) {
        switch kind {
        case .same: return (themeNSColor(0xB9D7A7), themeNSColor(0x21332B))
        case .changed: return (themeNSColor(0xF5D99A), themeNSColor(0x493D22))
        case .leftOnly: return (themeNSColor(0xFFAFB7), themeNSColor(0x49282D))
        case .rightOnly: return (themeNSColor(0xA6EBE3), themeNSColor(0x193C3C))
        }
    }
}

struct PanelDiffButton: View {
    @Environment(\.applicationTheme) private var theme
    @ObservedObject var store: Store
    @ObservedObject var model: PanelComparison
    var body: some View {
        HStack(spacing: 4) {
            Button { model.toggle() } label: { Label("Diff", systemImage: "arrow.left.arrow.right").foregroundStyle(model.active ? theme.accentColor : theme.foregroundColor) }
                .disabled(store.visibleSessions.count != 2 || store.showCommandHistory)
                .help(tr("Compare the visible contents of two terminal panes by text, not row position."))
            if model.active {
                Menu {
                    Text(tr("Diff · visible contents"))
                    Text("\(model.matches) =  ·  \(model.differences) ≠")
                    Text(tr("Original colors: match · Yellow: changed · Red: left only · Cyan: right only"))
                    if !model.message.isEmpty { Text(tr(model.message)) }
                    Divider()
                    Toggle(tr("Ignore whitespace"), isOn: $model.ignoreWhitespace)
                    Button(tr("Close Diff")) { model.stop() }
                } label: { Image(systemName: "chevron.down").font(.caption) }
                    .menuStyle(.borderlessButton).fixedSize()
                    .help(tr("Diff options and legend"))
            }
        }
    }
}
