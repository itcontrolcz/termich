import Foundation
import Combine

final class HistoryResults: ObservableObject {
    @Published private(set) var entries: [CommandHistory.Entry] = []
    @Published private(set) var loading = false
    @Published private(set) var hasOlder = false
    @Published private(set) var hasNewer = false
    @Published private(set) var error: String?
    private let history: CommandHistory
    private var query = ""
    private var target: String?
    private var before: Int64?
    private var previous: [Int64?] = []
    private var scheduled: DispatchWorkItem?
    private var running: DispatchWorkItem?
    private var generation = UUID()
    init(history: CommandHistory = .shared) { self.history = history }
    deinit { scheduled?.cancel(); running?.cancel() }
    func reload(query: String, target: String?) {
        self.query = query; self.target = target
        before = nil; previous = []; hasNewer = false
        // Do not display stale, non-matching commands while a new query is running.
        entries = []
        request(debounce: true)
    }
    func refresh() { request(debounce: true) }
    func older() {
        guard hasOlder, !loading, let last = entries.last else { return }
        previous.append(before); before = last.id; hasNewer = true
        request(debounce: false)
    }
    func newer() {
        guard !previous.isEmpty, !loading else { return }
        before = previous.removeLast(); hasNewer = !previous.isEmpty
        request(debounce: false)
    }
    private func request(debounce: Bool) {
        scheduled?.cancel(); running?.cancel()
        generation = UUID(); let generation = generation
        loading = true; error = nil
        let query = query, target = target, before = before
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.generation == generation else { return }
            self.running = self.history.loadPage(query, target: target, before: before) { [weak self] result in
                guard let self, self.generation == generation else { return }
                self.loading = false
                switch result {
                case .success(let rows):
                    self.entries = Array(rows.prefix(200)); self.hasOlder = rows.count > 200
                case .failure(let error):
                    self.entries = []; self.hasOlder = false; self.error = error.localizedDescription
                }
            }
        }
        scheduled = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (debounce ? 0.15 : 0), execute: work)
    }
}
