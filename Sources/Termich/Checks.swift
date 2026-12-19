import Foundation
import AppKit
import SwiftTerm
import SwiftUI

func runChecks() -> Never {
    _ = NSApplication.shared
    var failures = 0
    func check(_ condition: Bool, _ label: String) {
        print("\(condition ? "PASS" : "FAIL") \(label)")
        if !condition { failures += 1 }
    }
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    do {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        checkSingleInstance(in: dir, check: check)
        checkTerminalLinks(check: check)
        checkOutputScrollAnchor(check: check)
        checkInsertLines(check: check)
        checkMCF4(in: dir.appendingPathComponent("mc-f4"), check: check)
        checkIndependentThemes(in: dir, check: check)
        checkTextBrightness(in: dir, check: check)
        checkCopyAfterResize(check: check)
        checkCompletion(in: dir, check: check)
        checkTerminalHistorySearch(in: dir, check: check)
        checkContentComparison(check: check)
        checkPanelComparison(in: dir, check: check)
        checkSSHConfiguration(in: dir, check: check)
        checkSessionPresentation(in: dir, check: check)
        checkSessionFailures(in: dir, check: check)
        checkOptionMeta(check: check)
        checkSidebarControl(check: check)
        checkCommandHistory(in: dir, check: check)
        checkHistoryStorage(in: dir, check: check)
        checkHistoryDeduplication(in: dir, check: check)
        checkHomebrewUpdates(in: dir, check: check)
        checkUpdateLog(check: check)
        checkUpdateConfiguration(check: check)
        checkHomebrewNotice(check: check)
        checkUpdateWorkspace(in: dir, check: check)
        checkApplicationColors(in: dir, check: check)
        checkOutputHighlighting(in: dir, check: check)
        checkLogHighlighting(check: check)
        checkUnlimitedScrollback(check: check)
        checkOutputFlow(in: dir, check: check)
        checkVisibleOutputInterrupt(in: dir, check: check)
        checkKeyboard(check: check)
        checkFunctionKeys(check: check)
        checkMCInput(in: dir.appendingPathComponent("mc-input"), check: check)
        checkMCNavigation(in: dir.appendingPathComponent("mc-navigation"), check: check)
        checkMCSelectionScroll(in: dir.appendingPathComponent("mc-selection"), check: check)
        checkMouseSelection(check: check)
        checkTokenDoubleClick(check: check)
        checkSelectionAutoScroll(check: check)
        checkWheelScrolling(check: check)
        checkNewConnectionDoubleAction(in: dir, check: check)
        checkConnectionPickerKeyboard(in: dir, check: check)
        checkPrompts(in: dir, check: check)
        checkTerminalProtocols(check: check)
        checkFish(in: dir, check: check)
        checkThemes(in: dir, check: check)
        checkThemeImports(in: dir, check: check)
        checkWorkspaceProfiles(in: dir, check: check)
        checkLocalization(in: dir, check: check)
        checkLinkedScroll(in: dir, check: check)
        checkEditorScroll(in: dir, check: check)
        let suite = "TermichChecks." + UUID().uuidString
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let shellStore = Store(historyLocation: dir.appendingPathComponent("shell-history.json"), startInitial: false, preferences: preferences)
        check(shellStore.defaultShell == ShellCatalog.systemDefault, "Default shell follows system until configured")
        shellStore.preferredShell = "/bin/sh"
        shellStore.openDefaultShell()
        check(shellStore.active?.connection.target == "/bin/sh", "New local terminal uses selected shell")
        shellStore.toggleSplit()
        check(shellStore.secondarySession?.connection.target == "/bin/sh", "New split pane uses selected shell")
        let reloaded = Store(historyLocation: dir.appendingPathComponent("shell-history.json"), preferences: preferences)
        check(reloaded.preferredShell == "/bin/sh" && reloaded.active?.connection.target == "/bin/sh", "Shell preference persists and applies at startup")
        shellStore.preferredShell = "/nonexistent/termich-shell"
        check(shellStore.defaultShell == ShellCatalog.systemDefault, "Unavailable configured shell falls back safely")
        check(Set(ShellCatalog.choices.map(\.name)).isSuperset(of: ["csh", "sh", "bash", "zsh", "fish"]), "Settings catalog includes requested shells")
        try "Host prod staging\nHost * !disabled\nInclude *.conf\n".write(to: dir.appendingPathComponent("config"), atomically: true, encoding: .utf8)
        try "Host prod backup\nInclude config\n".write(to: dir.appendingPathComponent("extra.conf"), atomically: true, encoding: .utf8)
        let store = Store(historyLocation: dir.appendingPathComponent("history.json"), startInitial: false)
        let target = Connection(kind: "ssh", target: "prod")
        store.open(target); store.open(target)
        let matches = store.candidates(configURL: dir.appendingPathComponent("config")).filter { $0.kind == "ssh" }
        check(Set(matches.map(\.target)) == Set(["prod", "staging", "backup"]), "SSH aliases, glob Include, cyclic Include")
        check(matches.filter { $0.target == "prod" }.count == 1, "Alias deduplication")
        let restored = Store(historyLocation: dir.appendingPathComponent("history.json"), startInitial: false)
        check(restored.history == [target], "History persistence and deduplication")
        let exited = store.active!
        exited.terminal.startProcess(executable: "/bin/sh", args: ["-c", "exit 0"])
        let exitDeadline = Date().addingTimeInterval(5)
        while store.sessions.contains(where: { $0.id == exited.id }) && Date() < exitDeadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        check(store.sessions.count == 1 && store.selected == store.sessions.first?.id, "Shell exit closes active tab and selects remaining session")
        store.open(Connection(kind: "shell", target: "/bin/zsh"))
        let selected = store.selected
        let background = store.sessions.first!
        background.processTerminated(source: background.terminal, exitCode: 0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check(store.sessions.count == 1 && store.selected == selected, "Background exit preserves active tab")
        let last = store.active!
        last.processTerminated(source: last.terminal, exitCode: 0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check(store.sessions.isEmpty && store.selected == nil, "Last exit leaves empty session list")
        last.processTerminated(source: last.terminal, exitCode: 0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check(store.sessions.isEmpty, "Duplicate termination callback is harmless")
        store.open(Connection(kind: "shell", target: "/bin/zsh"))
        let first = store.active!
        store.open(Connection(kind: "shell", target: "/bin/zsh"))
        let second = store.active!
        first.terminal.feed(text: "ONLY_FIRST_TERMINAL\r\n")
        second.terminal.feed(text: "ONLY_SECOND_TERMINAL\r\n")
        store.query = "ONLY_FIRST"
        store.outputQuery = "ONLY_SECOND"
        check(store.matchingSessions.isEmpty && store.matchingOutputLines.count == 1, "Sidebar search excludes terminal output while output search remains independent")
        store.outputQuery = "ONLY_FIRST"
        check(store.matchingOutputLines.isEmpty && store.matchingSessions.isEmpty, "Active-output search excludes background sessions")
        first.context.updateDirectory("/ONLY_DIRECTORY")
        first.context.updateTitle("ONLY_APPLICATION")
        store.query = "ONLY_"
        check(store.matchingSessions.isEmpty, "Sidebar search excludes paths, application titles and terminal contents")
        store.query = "zsh"
        check(store.matchingSessions.count == 2, "Sidebar search matches connection names")
        store.query = ""; store.outputQuery = ""
        store.toggleSplit()
        check(store.selected == second.id && store.secondary == first.id && store.activeID == first.id, "Split shows two distinct live sessions")
        store.select(second.id)
        check(!store.focusedRight && store.activeID == second.id, "Left pane focus")
        store.select(first.id)
        check(store.focusedRight && store.activeID == first.id, "Right pane focus")
        store.toggleSplit()
        check(store.secondary == nil && store.sessions.count == 2 && !first.ended && !second.ended, "Unsplit preserves both sessions")
        store.toggleSplit()
        first.processTerminated(source: first.terminal, exitCode: 0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check(store.sessions.count == 1 && store.secondary == nil && store.selected == second.id, "Exit in split closes only ended session")
        second.processTerminated(source: second.terminal, exitCode: 0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check(store.sessions.isEmpty && store.secondary == nil && store.selected == nil, "Last split session exits cleanly")
        store.open(Connection(kind: "shell", target: "/bin/zsh"))
        store.open(Connection(kind: "shell", target: "/bin/zsh"))
        store.sessions.forEach { $0.started = true } // Render-only fixtures: do not launch shells.
        store.toggleSplit()
        let host = NSHostingView(rootView: TerminalSplit(store: store))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 400), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        host.layoutSubtreeIfNeeded()
        let left = store.primarySession!.terminal
        let right = store.secondarySession!.terminal
        left.feed(text: "RETAIN_LEFT_ON_SWITCH")
        right.feed(text: "RETAIN_RIGHT_ON_SWITCH")
        check(abs(left.frame.width - right.frame.width) <= 1 && left.frame.width > 400, "Rendered terminals split 1000pt equally")
        window.setContentSize(NSSize(width: 650, height: 400))
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        host.layoutSubtreeIfNeeded()
        check(abs(left.frame.width - right.frame.width) <= 1 && left.frame.width > 250 && left.frame.width < 350, "Rendered terminals stay equal after resizing")
        let previousRightID = store.secondary!
        store.toggleSplit()
        store.select(previousRightID)
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        host.layoutSubtreeIfNeeded()
        check(store.active?.terminal === right && right.window === window && left.window == nil && String(decoding: right.getTerminal().getBufferAsData(), as: UTF8.self).contains("RETAIN_RIGHT_ON_SWITCH"), "Switching single-pane session attaches selected terminal")
        let previousLeftID = store.sessions.first { $0.id != previousRightID }!.id
        store.select(previousLeftID)
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        host.layoutSubtreeIfNeeded()
        check(store.active?.terminal === left && left.window === window && right.window == nil && String(decoding: left.getTerminal().getBufferAsData(), as: UTF8.self).contains("RETAIN_LEFT_ON_SWITCH"), "Switching back restores retained terminal")
        window.close()
    } catch { check(false, "Config fixture: \(error)") }
    let terminal = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 500))
    terminal.startProcess(executable: "/bin/sh", args: ["-c", "printf '\\033[32mTERMICH_PTY_OK\\033[0m\\n'; pwd; sleep 0.1"], currentDirectory: "/tmp")
    let deadline = Date().addingTimeInterval(5)
    var text = ""
    repeat {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        text = String(decoding: terminal.getTerminal().getBufferAsData(), as: UTF8.self)
    } while !text.contains("TERMICH_PTY_OK") && Date() < deadline
    check(text.contains("TERMICH_PTY_OK"), "Actual shell PTY output")
    check(!text.contains("\u{1B}[32m"), "ANSI escape interpretation")
    check(text.contains("/tmp"), "Initial working directory")
    fflush(stdout)
    exit(failures == 0 ? 0 : 1)
}
