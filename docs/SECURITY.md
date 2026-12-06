# Security and privacy notes

Termich runs local processes with the current user's permissions. Terminal commands and remote systems retain their usual effects; the application is not a command sandbox.

SSH uses system OpenSSH and its configuration, agent and host-key verification. The application stores connection targets but does not store SSH passwords or copy private keys into color profiles. Private keys and live terminal output must not be added to this repository.

Linked scrolling shares explicit navigation only. Ordinary typing and commands are not broadcast. Editor navigation is sent only when the terminal reports an alternate screen or mouse-aware application; plain shells receive history scrolling instead.

Imported themes are parsed as color data, not executed. Invalid/incomplete palettes are rejected before replacing the selected theme. The original import file is preserved.

Before reporting a problem, remove credentials, addresses and sensitive output from logs/screenshots. This private repository has no public security-reporting channel configured yet.

Prompt styling writes only application-owned startup wrappers under Application Support/Termich. It does not rewrite user dotfiles. Installed Oh My Zsh themes remain executable shell scripts from the user’s installation; selecting one loads it in the new local zsh session. Built-in Git prompt text is passed through `psvar`, avoiding command substitution from branch names.
