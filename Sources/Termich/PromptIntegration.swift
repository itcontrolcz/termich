import Foundation

enum PromptIntegration {
    static func environment(for connection: Connection, style: String, environment: [String: String], directory: URL? = nil) throws -> [String: String] {
        guard connection.kind == "shell", URL(fileURLWithPath: connection.target).lastPathComponent == "zsh", style != "system" else { return environment }
        let home = URL(fileURLWithPath: environment["HOME"] ?? FileManager.default.homeDirectoryForCurrentUser.path)
        let root = PromptCatalog.ohMyZshRoot(environment: environment, home: home)
        let available = PromptCatalog.builtins.map(\.id) + PromptCatalog.themes(root: root, custom: environment["ZSH_CUSTOM"]).map(\.id)
        guard available.contains(style) else { return environment }
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Termich/ShellIntegration/v1")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let restore = #"""
        if [[ "$TERMICH_USER_ZDOTDIR_SET" == 1 ]]; then
          export ZDOTDIR="$TERMICH_USER_ZDOTDIR"
        else
          unset ZDOTDIR
        fi
        """#
        let remember = #"""
        export TERMICH_USER_ZDOTDIR="${ZDOTDIR:-$HOME}"
        export TERMICH_USER_ZDOTDIR_SET="${+ZDOTDIR}"
        """#
        var files: [String: String] = [:]
        for name in [".zshenv", ".zprofile", ".zshrc", ".zlogin"] {
            var script = restore + "\n" + "[[ ! -r \"${ZDOTDIR:-$HOME}/\(name)\" ]] || source \"${ZDOTDIR:-$HOME}/\(name)\"\n" + remember + "\n"
            if name == ".zshrc" {
                script += #"""
                if [[ -o login && -o rcs ]]; then
                  export ZDOTDIR="$TERMICH_PROMPT_DIR"
                else
                  source "$TERMICH_PROMPT_DIR/prompt.zsh"
                fi
                """#
            } else if name == ".zlogin" {
                script += "source \"$TERMICH_PROMPT_DIR/prompt.zsh\"\n"
            } else {
                script += "[[ ! -o rcs ]] || export ZDOTDIR=\"$TERMICH_PROMPT_DIR\"\n"
            }
            files[name] = script + "\n"
        }
        files["prompt.zsh"] = promptScript
        for (name, script) in files {
            let url = base.appendingPathComponent(name)
            try script.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
        var result = environment
        result["TERMICH_USER_ZDOTDIR"] = environment["ZDOTDIR"] ?? home.path
        result["TERMICH_USER_ZDOTDIR_SET"] = environment["ZDOTDIR"] == nil ? "0" : "1"
        result["TERMICH_PROMPT_DIR"] = base.path
        result["TERMICH_PROMPT_STYLE"] = style
        result["TERMICH_OMZ_ROOT"] = root?.path ?? ""
        result["ZDOTDIR"] = base.path
        return result
    }

    static let promptScript = #"""
    if [[ "$TERMICH_PROMPT_STYLE" == omz:* ]]; then
      ZSH_THEME="${TERMICH_PROMPT_STYLE#omz:}"
      if [[ -n "$TERMICH_OMZ_ROOT" && -r "$TERMICH_OMZ_ROOT/oh-my-zsh.sh" ]]; then
        if (( ! $+functions[git_prompt_info] )); then
          export ZSH="$TERMICH_OMZ_ROOT"
          zstyle ':omz:update' mode disabled
          source "$ZSH/oh-my-zsh.sh"
        else
          autoload -Uz colors && colors
          if [[ -r "${ZSH_CUSTOM:-$TERMICH_OMZ_ROOT/custom}/themes/$ZSH_THEME.zsh-theme" ]]; then
            source "${ZSH_CUSTOM:-$TERMICH_OMZ_ROOT/custom}/themes/$ZSH_THEME.zsh-theme"
          elif [[ -r "$TERMICH_OMZ_ROOT/themes/$ZSH_THEME.zsh-theme" ]]; then
            source "$TERMICH_OMZ_ROOT/themes/$ZSH_THEME.zsh-theme"
          fi
        fi
      fi
    else
      autoload -Uz add-zsh-hook
      setopt PROMPT_PERCENT
      typeset -g _termich_git_available=0
      if (( $+commands[git] )); then
        if [[ "$OSTYPE" != darwin* || "${commands[git]}" != /usr/bin/git ]] || /usr/bin/xcode-select -p >/dev/null 2>&1; then
          _termich_git_available=1
        fi
      fi
      function _termich_prompt_precmd {
        local branch=''
        if [[ "$TERMICH_PROMPT_STYLE" != classic ]] && (( _termich_git_available )); then
          branch=$(command git symbolic-ref --quiet --short HEAD 2>/dev/null || command git rev-parse --short HEAD 2>/dev/null)
        fi
        psvar[99]="${branch:+git:($branch)}"
        RPROMPT=''
        if [[ "$TERMICH_PROMPT_STYLE" == two-line ]]; then
          PROMPT='%F{2}%n@%m%f %F{4}%~%f %F{5}%99v%f'$'\n''%(?.%F{2}.%F{1})❯%f '
        elif [[ "$TERMICH_PROMPT_STYLE" == git ]]; then
          PROMPT='%F{2}%n@%m%f %F{4}%~%f %F{5}%99v%f %(?.%F{2}.%F{1})❯%f '
        else
          PROMPT='%F{2}%n@%m%f %F{4}%~%f %(?.%F{2}.%F{1})❯%f '
        fi
      }
      add-zsh-hook precmd _termich_prompt_precmd
      _termich_prompt_precmd
    fi
    """#
}
