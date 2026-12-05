import Foundation
import AppKit
import SwiftTerm

private final class FishTestTerminal: LocalProcessTerminalView {
    var received = Data()
    override func dataReceived(slice: ArraySlice<UInt8>) {
        received.append(contentsOf: slice)
        super.dataReceived(slice: slice)
    }
}

func checkFish(in directory: URL, check: (Bool, String) -> Void) {
    guard let fish = ShellCatalog.choices.first(where: { $0.name == "fish" && $0.available }) else {
        print("SKIP Fish is not installed")
        return
    }
    let home = directory.appendingPathComponent("fish-fixture")
    let data = home.appendingPathComponent("data/fish")
    do {
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        let history = (1...40).map { "- cmd: echo FISH_HISTORY_\($0)\n  when: \(1700000000 + $0)\n" }.joined()
        try history.write(to: data.appendingPathComponent("GreenTermRegression_history"), atomically: true, encoding: .utf8)
    } catch { check(false, "Fish fixture creation"); return }
    var env = ProcessInfo.processInfo.environment
    for key in ["COLUMNS", "LINES"] { env.removeValue(forKey: key) }
    env["HOME"] = home.path
    env["XDG_CONFIG_HOME"] = home.appendingPathComponent("config").path
    env["XDG_DATA_HOME"] = home.appendingPathComponent("data").path
    env["XDG_CACHE_HOME"] = home.appendingPathComponent("cache").path
    env["fish_history"] = "GreenTermRegression"
    env["TERM"] = "xterm-256color"
    env["LC_ALL"] = "en_US.UTF-8"
    let view = FishTestTerminal(frame: NSRect(x: 0, y: 0, width: 900, height: 500))
    view.startProcess(executable: fish.path, args: ["--no-config", "--interactive", "--init-command", "function fish_prompt; printf 'FISH> '; end; set -g fish_greeting ''"], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: home.path)
    func pump(_ duration: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(duration)) }
    func viewport() -> String {
        let terminal = view.getTerminal()
        return (0..<terminal.rows).map { terminal.getLine(row: $0)?.translateToString(trimRight: true) ?? "" }.joined(separator: "\n")
    }
    pump(1)
    view.send(txt: "for i in (seq 1 80); printf 'FISH_LINE_%03d\\n' $i; end\r")
    pump(1)
    let before = viewport()
    let beforeCursor = view.getTerminal().getCursorLocation()
    view.send([18]) // Ctrl-R history pager, with isolated history.
    pump(1)
    let during = viewport()
    view.send([27]) // Escape restores prompt.
    pump(0.5)
    let after = viewport()
    let report = "BEFORE cursor=\(beforeCursor) dims=\(view.getTerminal().getDims())\n\(before)\nDURING\n\(during)\nAFTER\n\(after)\nRAW\n" + String(decoding: view.received, as: UTF8.self).debugDescription
    try? report.write(to: URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("work/fish-debug.txt"), atomically: true, encoding: .utf8)
    check(before.contains("FISH_LINE_080"), "Actual fish renders long output")
    check(beforeCursor.y == view.getTerminal().rows - 1 && beforeCursor.x == 6, "Fish keyboard negotiation preserves prompt cursor")
    check(during.contains("FISH_HISTORY_"), "Actual fish history pager renders")
    check(during.components(separatedBy: "\n").first?.hasPrefix("FISH_LINE_") == true && !during.contains("FISH_Lfor"), "Fish pager does not overwrite previous output")
    check(!after.contains("Search again") && !after.contains("search:") && after.contains("FISH_LINE_080"), "Actual fish dismisses history pager cleanly")
    view.send(txt: "exit\r")
    pump(0.2)
}
