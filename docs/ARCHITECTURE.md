# Architecture

## Current macOS implementation

- SwiftUI/AppKit provides windows, settings, session list and pane layout.
- `Session` retains a real SwiftTerm terminal surface and PTY-backed process.
- `Store` manages sessions, focus, pane assignments, histories, themes and preferences.
- The terminal mount reparents the retained surface without temporarily shrinking it to a zero-sized grid, preserving output when switching panes.
- System OpenSSH provides SSH transport; installed login shells provide local sessions.
- Theme import parses property lists and converts color components to sRGB.
- Linked scrolling is an explicit group of session IDs, restricted to visible members. It never uses a generic keyboard-broadcast channel.

## Source map

| File | Responsibility |
| --- | --- |
| `Sources/Termich/App.swift` | App, session/store models and principal UI |
| `WindowLayout.swift` | 1–4 pane layout and resize behavior |
| `LinkedScroll.swift` | Linked scroll routing and menu |
| `Profiles.swift` | Font handling, profile drafts and editor |
| `Themes.swift` | Theme model, palette catalogue and preview |
| `ThemeImport.swift` | `.itermcolors` parsing and persistence |
| `ShellSettings.swift` | Shell and profile settings |
| `Localization.swift` | Localization helpers and language settings |
| `*Checks.swift` | Isolated self-checks and real PTY integrations |
| `Resources` | App icon and Czech/English strings |
| `Vendor/SwiftTerm` | Vendored emulator and PTY integration |

## Storage compatibility

The application is Termich, with bundle ID `cz.itcontrol.termich` and connection history at `~/Library/Application Support/Termich/connections.json`. Application preferences store profiles, default shell, language and font compatibility defaults. No private-key or password database is created.

## Multi-platform direction

macOS remains the priority. A future native Rust core could share workspace state, a versioned profile schema and portable PTY integration while preserving the native macOS interface. Windows/Linux would need their own verified frontend, packaging, shell/SSH integration and renderer tests. This is a proposal, not current functionality. See [the platform plan](PLATFORM-PLAN.txt).

Prompt styles are stored in application preferences and copied to new sessions. `PromptIntegration.swift` prepares a private `ZDOTDIR` wrapper only for styled local zsh sessions. User startup files remain intact; their effective `ZDOTDIR` is restored after startup. Built-in prompt functions use ANSI palette indexes and safe zsh `psvar` expansion for branch text. Installed Oh My Zsh themes are sourced from their existing installation.
