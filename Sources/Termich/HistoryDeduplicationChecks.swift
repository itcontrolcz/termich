import Foundation

func checkHistoryDeduplication(in directory: URL, check: (Bool, String) -> Void) {
    let path = directory.appendingPathComponent("history-deduplication.sqlite")
    do {
        let db = HistoryDatabase(url: path, keyProvider: { Data(repeating: 3, count: 32) })
        try db.open()
        try db.record("tail -n50 /access.log", target: "ssh:first")
        try db.record("tail -f /access.log", target: "ssh:first")
        try db.record("ls", target: "ssh:first")
        for _ in 0..<60 { try db.record("tail -f /access.log", target: "ssh:first") }
        try db.record("tail -f /access.log", target: "ssh:second")
        let all = try db.page("", target: nil, before: nil, limit: 200)
        check(all.count == 4 && all.filter { $0.command == "tail -f /access.log" && $0.target == "ssh:first" }.count == 1,
              "History shows the latest identical command once per connection, including older repeated records")
        let suggestions = try db.suggestions("tail ", target: "ssh:first")
        check(suggestions.map(\.command) == ["tail -f /access.log", "tail -n50 /access.log"],
              "Repeated commands do not crowd older distinct commands out of history suggestions")
        var before: Int64?, paged: [CommandHistory.Entry] = []
        while true {
            let rows = try db.page("", target: nil, before: before, limit: 1)
            guard let row = rows.first else { break }
            paged += rows; before = row.id
        }
        check(paged.map(\.id) == all.map(\.id), "History keyset pagination never repeats an older occurrence on another page")
        let output = directory.appendingPathComponent("deduplicated-export.txt")
        check(try db.export("tail", target: "ssh:first", to: output) == 2, "Filtered history export follows the same unique-command view")
        try db.setEncryption(true)
        check(try db.page("", target: nil, before: nil, limit: 200).count == 4, "Encrypted histories keep the same per-connection deduplication")
    } catch { check(false, "History deduplication: \(error)") }
}
