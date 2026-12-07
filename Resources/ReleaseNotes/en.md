# Termich 0.15.0

- Unlimited terminal output scrollback replaces the 500-line limit; older rows use a private session file and a bounded cell cache.
- More compact session/history rows, with copy and insert icons beside each command.
- Drag selections to the terminal's top or bottom edge to scroll and select more available text automatically.
- Sidebar visibility works through native right-click/Control-click and Settings → General.
- Settings → Keyboard and the Keyboard menu offer None/Both/Left/Right Option as Meta. Changes apply immediately.
- Homebrew updates offer a separate list of other outdated packages. Nothing is selected automatically; upgrade only what you choose.
- Optional persistent local signing in General settings reuses a private Keychain identity for future Homebrew builds, helping preserve folder permissions across updates. Switching identities may require one more macOS approval. This is not Apple notarization.

This release includes the full-size, indexed command history and optional encrypted storage introduced in 0.14. Close older app copies before enabling history encryption.
