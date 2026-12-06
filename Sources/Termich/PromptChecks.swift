import Foundation
import AppKit
import SwiftTerm

private final class PromptTestTerminal: LocalProcessTerminalView {
    var received = Data()
    override func dataReceived(slice: ArraySlice<UInt8>) { received.append(contentsOf: slice); super.dataReceived(slice: slice) }
}

func checkPrompts(in directory: URL, check: (Bool, String) -> Void) {
    do {
        let home = directory.appendingPathComponent("prompt-home")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        for (file, label) in [(".zshenv", "env"), (".zprofile", "profile"), (".zshrc", "rc"), (".zlogin", "login")] {
            var text = "print -r -- \(label) >> \"$HOME/startup-order\"\n"
            if file == ".zshenv" { text += "typeset USER_ENV_MARKER=preserved\n" }
            if file == ".zshrc" { text += "setopt PROMPT_SUBST\nPROMPT='USER_CONFIG> '\nHISTFILE=\"$HOME/original-history\"\nalias termich_fixture='print preserved-alias'\n" }
            try text.write(to: home.appendingPathComponent(file), atomically: true, encoding: .utf8)
        }
        let originalRC = try Data(contentsOf: home.appendingPathComponent(".zshrc"))
        var env = ProcessInfo.processInfo.environment
        for key in Array(env.keys) where key.hasPrefix("TERMICH_") || ["ZDOTDIR", "ZSH", "ZSH_CUSTOM", "COLUMNS", "LINES"].contains(key) { env.removeValue(forKey: key) }
        env["HOME"] = home.path; env["TERM"] = "xterm-256color"; env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        let zsh = Connection(kind: "shell", target: "/bin/zsh")
        let integration = directory.appendingPathComponent("prompt integration ' files")
        func run(_ environment: [String: String], command: String, login: Bool = true, cwd: URL? = nil) throws -> String {
            let process = Process(); let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = (login ? ["-l"] : []) + ["-i", "-c", command]
            process.environment = environment; process.currentDirectoryURL = cwd ?? home
            process.standardOutput = pipe; process.standardError = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile(); process.waitUntilExit()
            return String(decoding: data, as: UTF8.self)
        }
        let unchanged = try PromptIntegration.environment(for: zsh, style: "system", environment: env, directory: integration)
        check(unchanged == env && !FileManager.default.fileExists(atPath: integration.path), "System prompt leaves shell environment and configuration untouched")
        let classic = try PromptIntegration.environment(for: zsh, style: "classic", environment: env, directory: integration)
        let output = try run(classic, command: "print -r -- MARKER:$USER_ENV_MARKER; print -r -- HISTORY:$HISTFILE; print -r -- DOTDIR:${ZDOTDIR-unset}; termich_fixture; _termich_prompt_precmd; print -P -- \"$PROMPT\"")
        let order = try String(contentsOf: home.appendingPathComponent("startup-order")).split(separator: "\n").map(String.init)
        check(order == ["env", "profile", "rc", "login"], "Prompt integration preserves login startup file order")
        check(output.contains("MARKER:preserved") && output.contains("preserved-alias") && output.contains("HISTORY:" + home.appendingPathComponent("original-history").path) && output.contains("DOTDIR:unset"), "Prompt integration preserves globals, aliases, history and unset ZDOTDIR")
        check(output.contains("\u{1B}[32m") && output.contains("\u{1B}[34m"), "Classic prompt renders distinct user and directory colors")
        check(try Data(contentsOf: home.appendingPathComponent(".zshrc")) == originalRC, "Prompt choice never rewrites user zshrc")
        let nonLogin = try run(classic, command: "print -r -- NONLOGIN:${ZDOTDIR-unset}; print -P -- \"$PROMPT\"", login: false)
        check(nonLogin.contains("NONLOGIN:unset") && nonLogin.contains("❯"), "Non-login interactive zsh restores its startup location")
        let custom = directory.appendingPathComponent("custom dotdir ' space")
        try FileManager.default.createDirectory(at: custom, withIntermediateDirectories: true)
        try "typeset CUSTOM_DOTDIR_OK=yes\n".write(to: custom.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
        var customEnv = env; customEnv["ZDOTDIR"] = custom.path
        let customOutput = try run(PromptIntegration.environment(for: zsh, style: "two-line", environment: customEnv, directory: integration), command: "print -r -- CUSTOM:$CUSTOM_DOTDIR_OK:$ZDOTDIR; print -r -- \"$PROMPT\"")
        check(customOutput.contains("CUSTOM:yes:" + custom.path) && customOutput.contains("\n"), "Custom ZDOTDIR with spaces and quotes is preserved")
        let redirectedHome = directory.appendingPathComponent("redirected-home")
        let redirectedConfig = redirectedHome.appendingPathComponent(".config/zsh")
        try FileManager.default.createDirectory(at: redirectedConfig, withIntermediateDirectories: true)
        try "export ZDOTDIR=\"$HOME/.config/zsh\"\n".write(to: redirectedHome.appendingPathComponent(".zshenv"), atomically: true, encoding: .utf8)
        try "typeset REDIRECTED_RC_OK=yes\n".write(to: redirectedConfig.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
        var redirectedEnv = env; redirectedEnv["HOME"] = redirectedHome.path
        let redirectedOutput = try run(PromptIntegration.environment(for: zsh, style: "classic", environment: redirectedEnv, directory: integration), command: "print -r -- REDIRECTED:$REDIRECTED_RC_OK:$ZDOTDIR")
        check(redirectedOutput.contains("REDIRECTED:yes:" + redirectedConfig.path), "ZDOTDIR redirected by user zshenv is honored")
        let repo = directory.appendingPathComponent("prompt-git")
        try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        func git(_ arguments: [String]) throws {
            let process = Process(); process.executableURL = URL(fileURLWithPath: "/usr/bin/git"); process.arguments = arguments; process.currentDirectoryURL = repo; process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice; try process.run(); process.waitUntilExit()
            if process.terminationStatus != 0 { throw CocoaError(.fileReadUnknown) }
        }
        try git(["init", "--quiet"])
        try git(["symbolic-ref", "HEAD", "refs/heads/$(touch${IFS}PROMPT_INJECTION)%F{1}"])
        let gitEnv = try PromptIntegration.environment(for: zsh, style: "git", environment: env, directory: integration)
        let gitOutput = try run(gitEnv, command: "_termich_prompt_precmd; print -P -- \"$PROMPT\"", cwd: repo)
        check(gitOutput.contains("git:(") && gitOutput.contains("PROMPT_INJECTION") && !FileManager.default.fileExists(atPath: repo.appendingPathComponent("PROMPT_INJECTION").path), "Git branch text is displayed without command substitution")
        let ssh = try PromptIntegration.environment(for: Connection(kind: "ssh", target: "fixture"), style: "git", environment: env, directory: integration)
        let sh = try PromptIntegration.environment(for: Connection(kind: "shell", target: "/bin/sh"), style: "git", environment: env, directory: integration)
        check(ssh == env && sh == env, "Prompt styling does not change SSH or other shells")
        let suite = "TermichPromptChecks." + UUID().uuidString
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let store = Store(historyLocation: directory.appendingPathComponent("prompt-history.json"), startInitial: false, preferences: preferences)
        store.promptStyle = "two-line"; store.open(zsh)
        let reloaded = Store(historyLocation: store.historyURL, startInitial: false, preferences: preferences)
        check(reloaded.promptStyle == "two-line" && store.active?.promptStyle == "two-line", "Prompt choice persists and is inherited by new sessions")
        store.promptStyle = "classic"
        check(store.active?.promptStyle == "two-line", "Changing prompt choice preserves existing sessions")
        let view = PromptTestTerminal(frame: NSRect(x: 0, y: 0, width: 900, height: 500))
        view.startProcess(executable: "/bin/zsh", args: ["-l"], environment: classic.map { "\($0.key)=\($0.value)" }, currentDirectory: home.path)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        view.send(txt: "false\r")
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        check(String(decoding: view.received, as: UTF8.self).contains("\u{1B}[31m❯"), "Actual interactive zsh prompt shows failed command status in red")
        view.send(txt: "exit\r")
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        let fixture = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("work/ohmyzsh")
        if FileManager.default.fileExists(atPath: fixture.appendingPathComponent("oh-my-zsh.sh").path) {
            var omzEnv = env; omzEnv["ZSH"] = fixture.path
            try "zstyle ':omz:update' mode disabled\n".write(to: home.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
            for name in ["robbyrussell", "agnoster"] {
                let selected = try PromptIntegration.environment(for: zsh, style: "omz:" + name, environment: omzEnv, directory: integration)
                let result = try run(selected, command: "print -r -- OMZ_THEME:$ZSH_THEME; print -r -- OMZ_FUNCTION:${+functions[git_prompt_info]}; print -P -- \"$PROMPT\"; print -r -- OMZ_READY")
                check(result.contains("OMZ_THEME:" + name) && result.contains("OMZ_FUNCTION:1") && result.contains("OMZ_READY") && !result.contains("command not found"), "Actual Oh My Zsh theme loads: " + name)
            }
            try "zstyle ':omz:update' mode disabled\nZSH_THEME=robbyrussell\nsource \"$ZSH/oh-my-zsh.sh\"\n".write(to: home.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
            let existingEnv = try PromptIntegration.environment(for: zsh, style: "omz:agnoster", environment: omzEnv, directory: integration)
            let existing = try run(existingEnv, command: "print -r -- CHANGED_THEME:$ZSH_THEME; print -r -- PROMPT_BUILDER:${+functions[build_prompt]}; print -P -- \"$PROMPT\"")
            check(existing.contains("CHANGED_THEME:agnoster") && existing.contains("PROMPT_BUILDER:1") && !existing.contains("command not found"), "Selected Oh My Zsh theme overrides the user's configured theme")
        } else { print("SKIP Official Oh My Zsh fixture is not present") }
    } catch { check(false, "Prompt integration fixture: \(error)") }
}
