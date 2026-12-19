Termich 0.17.23

Native macOS terminal with a searchable left session list, 1–4 live panes,
SSH suggestions from history and ~/.ssh/config, configurable shell, editable
color/font profiles, iTerm2 .itermcolors import, and linked scrolling.

STATUS
This source currently builds for macOS 13+ only. Linux and Windows ports are
planned; this repository does not yet contain working builds for those systems.
No Node.js, Java, Python, Homebrew, or other application runtime is required to
run Termich. Shells such as fish are optional and must be available if selected.
The default shell uses the existing system shell.

BUILD (developers only)
Requires Xcode or Command Line Tools with Swift 5.9+.
Run ./build.command to build a standalone .app and ZIP, or swift build -c release.
SwiftTerm and SQLCipher are vendored; no package downloads are needed.
The build script signs locally with an ad-hoc signature, without Apple notarization.

HOMEBREW (local source build, Apple Silicon)
Requires Homebrew and current Xcode/Command Line Tools compatible with your macOS.
brew tap itcontrolcz/termich https://github.com/itcontrolcz/termich
brew trust --formula itcontrolcz/termich/termich
brew install --formula itcontrolcz/termich/termich
Launch with: termich
The Homebrew build updates from the app using brew update and targeted brew upgrade.
See docs/HOMEBREW.md for details.

COMMAND HISTORY
The clock button or Command-Shift-R opens a full-size history tab. The top search
field filters rows live and highlights matches. Searches use a background full-text
index with bounded caches and 200-row pages. Settings > General offers optional
encryption of commands and the index, with a key stored in this Mac's Keychain.
Encryption is off by default; searching may be slower when enabled. Command
arguments may contain passwords. See docs/USAGE.md for privacy and recovery limits.

SHORTCUTS
Command-N: new local shell
Command-T: choose a connection
Command-D: toggle 1/2 panes; toolbar layout menu offers 1–4 panes
Command-F: search the active terminal
Command-comma: settings

PROFILES
Settings > Profiles: import .itermcolors and edit profile colors, font and size.
Built-in profiles are copied when edited; custom/imported profiles can be updated.
Font controls are always visible in the profile editor, with a live font preview.
SSH keys, agent and host-key checks are handled by the system OpenSSH client.
Connection history stores targets. Optional local command history stores recognized
shell commands; passwords and arbitrary terminal input are not recorded.

VERIFICATION
After building, run .build/release/Termich --self-test.
Tests use isolated preferences and temporary history files. The fish integration
check is skipped when fish is not installed. An optional upstream import fixture
may be provided at work/Dracula.itermcolors.

DEPENDENCIES AND LICENSING
SQLCipher Community Edition 4.21.0 is included: Vendor/SQLCipher/LICENSE.md.
SwiftTerm 1.5.1 is included under its MIT license: Vendor/SwiftTerm/LICENSE.
Local changes cover explicit process termination, working directory, focus hooks,
and private keyboard-protocol cursor/SGR handling (upstream PR #500).
Termich's original source is available under the MIT license: LICENSE.
Third-party components retain their respective licenses; see docs/THIRD_PARTY.md.

PLATFORM PLAN
See docs/PLATFORM-PLAN.txt for the proposed native cross-platform direction.

LINKED SCROLLING
Use the chain icon in each pane header to select at least two visible panes,
or use the toolbar chain menu to link all visible panes. Wheel/trackpad and
Page Up/Down are linked; normal typing and commands are never broadcast.
Scrollback moves by equal row deltas. Mouse-aware applications receive wheel
reports; full-screen applications without mouse reporting receive page keys.
Independent applications can wrap or page differently, so this is navigation
linking, not a file-aware diff/alignment feature. Scrollback thumb dragging links
only terminal history. Hidden/closed sessions receive no shared scroll input.
Integration checks exercise Vim, macOS nano (Pico), and mc viewer when installed.
FreeBSD ee is not available on the build host and has not been tested directly.

LANGUAGE AND HELP
Settings > General > Language offers system default, Czech and English.
Restart after changing the language. All translations are bundled in Resources;
build.command copies them into the standalone app before signing.
Hover tooltips describe toolbar icons, pane links, session selection and profile
font/color controls. Font, size and live preview are inside the profile editor.

BRANDING
App name: Termich. Approved icon source is in Assets, with AppIcon.icns in Resources.

IN-APP UPDATES
Use the update icon in the top toolbar or Termich > Check for Updates.
Automatic checks run at launch and every four hours while the app is running.
Release notes are available before and after updating. Settings > General can
restore SSH/local session targets, pane layout, focus and linked scrolling.
SSH reconnects; running programs and unsaved edits cannot survive the restart.
Versions older than 0.11.0 need one manual download to enable updates.

### Optional command suggestions

In Settings > Keyboard, choose Native shell (default) or Termich suggestions. Termich completes local executable names and SSH aliases. In SSH sessions it suggests common command names and this connection's recorded history; it does not inspect remote executables or files. Suggestions require a recognized single-line prompt and the cursor at the end. Down enters suggestions at the first row; Up/Down navigate. Enter inserts the selected row without executing; a mouse click selects and inserts in one action. A subsequent Enter runs the command. Tab stays with the native shell; Escape closes suggestions. Password prompts and leading-space private commands are excluded.

Homebrew adds a stable link at `~/Applications/Termich.app`, retained across upgrades. Launch Termich from that folder or Spotlight.

Download the macOS ZIP from GitHub Releases, or install through Homebrew.

Ctrl+R opens searchable command history for the current connection at a recognized single-line shell prompt. Type to filter, use Up/Down to select, Enter or click to insert without running, and Escape to keep the draft. Settings > Keyboard can restore native shell Ctrl+R. The search uses commands recorded locally by Termich, including for SSH sessions.

Command-click opens HTTP/HTTPS links in terminal output, including localhost addresses and soft-wrapped URLs. Scrolling up pauses following new output; scroll to the bottom to resume.

With exactly two terminal panes visible, Diff colors matching and differing visible text directly in both panes, aligning content across inserted and deleted lines. It compares current viewports, not entire remote files, and does not send editing commands. The arrow beside Diff provides the color legend and Ignore whitespace. Ctrl+R also offers a manual This connection / All Termich scope switch; reopening search resets it to the current connection.
