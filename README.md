<p align="center"><img src="Assets/AppIcon-source.png" width="112" alt="Termich icon"></p>

# Termich

A fast, native terminal by **ITcontrol**, built for working with several local and SSH sessions side by side.

[Latest macOS preview](https://github.com/itcontrolcz/termich/releases/tag/v0.17.30) · [All releases](https://github.com/itcontrolcz/termich/releases) · [Changelog](CHANGELOG.md)

**Current source/Homebrew version: 0.17.30 · macOS 13+ · Apple Silicon build verified.** Windows and Linux are planned, not implemented. End users do not need Node.js, Java, Python, Homebrew, or Rust to run the macOS app.

[Česky](docs/README.cs.md) · [User guide](docs/USAGE.md) · [Build](docs/BUILD.md) · [Architecture](docs/ARCHITECTURE.md) · [Roadmap](docs/ROADMAP.md)

## Features

- A left session list with pinned, click-to-show, and auto-hide modes; reported user/server first, path and program beneath.
- Separate searches for open sessions and active terminal output.
- One to four live panes: two side by side, three columns, or a four-pane 2×2 grid.
- Linked scrolling for selected visible panes, without broadcasting typed commands.
- Local shells and system OpenSSH; connection suggestions from app history and `~/.ssh/config`.
- Inspect per-connection buffer memory estimates, retained rows and disk history with the memory-chip toolbar button or View > Connection memory usage. Process RAM and its peak are shown separately; the overview scans no terminal text.
- Connection names in the sidebar prioritize the server; full login identities remain in tooltips and terminal headers.
- Reorder open connections by dragging them above or below another row in the sidebar.
- A configurable default shell: sh, bash, zsh, csh, tcsh, and fish when installed.
- Separate zsh prompt styles: Classic, Git, Two lines, or an installed Oh My Zsh theme.
- Editable color profiles, font family, size, cursor color, selection, and all 16 ANSI colors.
- Eight built-in themes and `.itermcolors` import, including sRGB and Display P3 conversion. Compatible with free themes distributed as `.itermcolors`, such as [iTerm2-Color-Schemes](https://github.com/mbadolato/iTerm2-Color-Schemes/tree/master/iterm2). Other theme formats are not currently supported.
- Czech and English interfaces and hover help.
- Automatic tab removal when a session exits.

Homebrew Soft offers muted green text on a near-black background; Homebrew Blue uses a softer blue palette with the same minimal terminal style.

## History export and SSH configuration

In command history, use **Export TXT…** to save every result matching the current search and **All connections** filter, including older result pages. The UTF-8 file contains timestamps, connection names and commands, newest first. Export runs in the background and produces a plain-text file even when the history database is encrypted.

Click **SSH** in the top toolbar, or open **Settings → SSH → Open SSH editor…** to edit `~/.ssh/config` and its included files. Includes support nesting, quoted paths, environment variables, home directories and wildcard paths. Relative user Include paths are resolved from `~/.ssh`, following [OpenSSH's configuration rules](https://man.openbsd.org/ssh_config#Include). Host-dependent token paths can be opened manually. The editor lists conditional Include files without executing `Match exec` or connecting to a server. Search the contents of all loaded configurations, including Include files. Results show the matching line and its file/line number; clicking a result opens that file at the match. File names and paths are not searched. Enter or Command-G (Shift-Command-G for previous) moves across matches in all files; Command-F focuses search. The close button and Escape offer save/discard/cancel for unsaved edits. Save or revert an edit before switching files; external changes are detected before saving. Changes apply to new SSH connections.

## Connection labels

MC and other structured terminal titles show the reported user/server first, with the path and program underneath. If a host is not reported, the saved connection alias stays visible. Hover for full details and the original alias.

<img src="docs/screenshots/connection-details.png" width="290" alt="Connections show the server first and the path with MC beneath">

## Colorful prompts

Open **Settings → Prompt** to choose Classic, Git or Two lines. Each preset colors the user, working directory and prompt separately; Git variants also show the branch when Git is available. These presets need no Oh My Zsh installation. Installed Oh My Zsh themes are listed separately.

Prompt styles and terminal color profiles can be combined independently. Choose **Shell configuration** to keep your existing prompt. A choice applies to new local zsh sessions; use the **Use zsh** button if your current default is another shell. Existing sessions and SSH targets keep their shell configuration.

![Prompt settings](docs/screenshots/prompt-settings.png)

## Keyboard and text selection

Choose None, Both, Left only or Right only Option as Meta in **Settings → Keyboard**
or the **Keyboard** menu. The unused Option side still types keyboard-layout
characters. Changes apply immediately. Drag a selection into the terminal's top
or bottom edge to scroll and select more available text automatically.

![Keyboard settings](docs/screenshots/keyboard-settings.png)

## Linked scrolling

Lock scrolling across selected visible terminals using the chain icon. This is useful when comparing two configuration files or following the same section in several sessions: scrollback moves by the same number of rows; supported full-screen editors receive matching navigation events. Link two, three or four visible panes, and unlink them at any time.

Typed commands are **never broadcast**. This links navigation, not file contents: different wrapping, file lengths and editor layouts can affect alignment. See [linked scrolling details](docs/USAGE.md).

## Install

Choose either option for macOS 13+ on Apple Silicon:

| Option | How it works |
| --- | --- |
| [Download the app ZIP](https://github.com/itcontrolcz/termich/releases/tag/v0.17.30) | Ready to run; no build tools required. **Not Apple-notarized:** macOS can require manual security approval on installation or an update. |
| **Homebrew source build** | Compiles on your Mac. Requires Homebrew and Swift 5.9+ from Xcode/Command Line Tools. Updates from the app run Homebrew in the background. |

[All releases and downloads](https://github.com/itcontrolcz/termich/releases) · [Changelog](CHANGELOG.md)

```sh
brew tap itcontrolcz/termich https://github.com/itcontrolcz/termich
brew trust --formula itcontrolcz/termich/termich
brew install --formula itcontrolcz/termich/termich
termich
```

Older Homebrew versions without `brew trust` can omit that line. This is our own tap. The app builds locally; it does not disable Gatekeeper. Quit any older ZIP copy before opening the Homebrew version. See [Homebrew installation and updates](docs/HOMEBREW.md). Intel, Linux and Windows binaries are not available yet.


Application colors can be chosen independently in **Settings → Profiles → Application appearance** (for example Nord with a Homebrew terminal). The profile editor also provides a **Terminal text brightness** slider with a live preview.

Automatic log highlighting recognizes HTTP access records and User-Agent fields in JSON/text logs, distinguishes adjacent IP addresses and emphasizes browser products and declared bots. Configure or disable it in the profile editor; its live log preview uses the same native renderer as open sessions. Unknown formats retain general highlighting.

![Automatic log highlighting](docs/screenshots/log-highlighting.png)

## Screenshots

Real application views with synthetic demo data; no real server details are shown.

![Two sessions with linked scrolling](docs/screenshots/workspace.png)

| Four-pane workspace | Profile and font editor |
| --- | --- |
| ![Four panes](docs/screenshots/four-panes.png) | ![Profile editor](docs/screenshots/profile-editor.png) |

![Built-in theme previews](docs/screenshots/themes.png)

## Get started

For developers on macOS, with Xcode or Swift 5.9+ Command Line Tools installed:

```sh
./build.command
```

This creates a standalone `Termich.app` and ZIP next to the repository directory. The script uses vendored SwiftTerm and SQLCipher sources and the Sparkle framework and requires no package downloads. The local build has an ad-hoc signature; public distribution still needs Apple signing/notarization.

For end users, extract the app ZIP and move the application to Applications. Optional shells such as fish must already be installed if selected. The default shell uses the existing system shell.

## Platform status

| Platform | Status |
| --- | --- |
| macOS 13+, Apple Silicon | Implemented and locally verified |
| macOS Intel | Source may be built on Intel; not verified here |
| Windows | Planned; no installer or working port yet |
| Linux | Planned; no package or working port yet |

## Important behavior

SSH authentication, key paths, agent integration, and host-key checks are handled by the system `ssh` client. The app does not import private keys into profiles or store passwords. UTF-8 is the current terminal encoding.

Linked scrolling mirrors navigation, not file contents. Different wrapping, editor layouts and document lengths can change visible alignment. Vim, macOS nano/Pico and mc viewer were tested; FreeBSD ee was not available for a direct test. See the [user guide](docs/USAGE.md).

## Project status and licensing

This is an early development version. Review the [known limitations](docs/ROADMAP.md) before relying on unverified workflows. Termich is available under the [MIT license](LICENSE). Third-party components retain their respective licenses. See [third-party notices](docs/THIRD_PARTY.md).

[Verification](docs/TESTING.md) · [Security notes](docs/SECURITY.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)

### Automatic output highlighting

![Automatic highlighting settings](docs/screenshots/highlighting-settings.png)

Termich highlights statuses, valid IP and MAC addresses, URLs, paths, timestamps and recognizable BSD/GNU long file listings locally, including SSH output without server setup. Long listings distinguish directories, executables, symlinks, regular files, permissions, owners, sizes and dates.

Use **Settings → Profiles → Edit profile → Automatic highlighting** to enable groups, choose their colors and add up to 32 custom words or phrases. The live preview uses the same native renderer and rules as terminal sessions. Imported `.itermcolors` themes inherit highlighting colors from their ANSI palette.

Application-provided colors, backgrounds and text styles take priority. Highlighting is disabled on the alternate screen used by many full-screen applications. Use the highlighter toolbar button or **⌘⇧H** to pause or resume highlighting. Plain lists of names cannot reliably distinguish directories from files. Custom rules match literal phrases, case-insensitively; they do not execute regular expressions or shell commands.

Full-screen applications using the alternate screen, such as Midnight Commander, use a fixed xterm ANSI palette. Switching terminal profiles changes the shell appearance while keeping those application colors stable. Truecolor and extended indexed application colors remain unchanged.

Use **Home / Fn+Left** to jump to the beginning of terminal history and **End / Fn+Right** to return to the latest output. Linked histories follow these jumps. Full-screen applications receive their normal Home/End keys.

### In-app updates

Use the update icon in the top toolbar or **Termich → Check for Updates…**. Automatic checks run at launch, when returning to the app and every five minutes while Termich is running; a new version appears in the toolbar without interrupting typing. Review release notes before installing. Each newly installed build also opens its bundled release notes, available again through **What’s New in Termich**.

Updates download and install in the app after verification of their Ed25519 signature. In **Settings → General**, choose whether to check automatically and restore sessions after updating. Restoration reopens local shells/SSH targets, pane layout, focus and linked scrolling. Local directories return when reported by the shell. SSH may require authentication again. **Running programs, unsaved edits and the previous terminal screen cannot survive the restart.** Finish work before choosing Restart and Update. Versions before 0.11.0 require one manual download to enable in-app updates.

See [update publishing](docs/UPDATES.md) for maintainers.

### Local command history

Use the toolbar clock or **⌘⇧R** to open command history as a full-size workspace tab alongside your sessions. Type in the top search field to filter rows live and highlight matching text. Search all connections or the last active connection, copy commands, or insert them without running them. Indexed searches run in the background with bounded caches and 200-row pages. Optional encryption in **Settings → General** protects both commands and the index; its key is stored in this Mac's Keychain. Commands may include sensitive arguments. See [history and privacy controls](docs/USAGE.md#command-history).

![Searchable command history](docs/screenshots/command-history.png)

Option+Left/Right navigate by words. ⌘T opens the connection picker with the default local shell first; Enter opens that choice.

### Optional command suggestions

In Settings > Keyboard, choose Native shell (default) or Termich suggestions. Termich completes local executable names and SSH aliases. In SSH sessions it suggests common command names and this connection's recorded history; it does not inspect remote executables or files. Suggestions require a recognized single-line prompt and the cursor at the end. Down enters suggestions at the first row; Up/Down navigate. Enter inserts the selected row without executing; a mouse click selects and inserts in one action. A subsequent Enter runs the command. Tab stays with the native shell; Escape closes suggestions. Password prompts and leading-space private commands are excluded.

Homebrew adds a stable link at `~/Applications/Termich.app`, retained across upgrades. Launch Termich from that folder or Spotlight.

With This connection / All Termich history enabled, Ctrl+R opens a searchable list of the current connection's recorded commands. Repeated Ctrl+R switches between this connection and all Termich commands, including from the focused search field. Enter inserts without running; Escape keeps the draft. Native-shell-only mode passes Ctrl+R through unchanged.

To include earlier commands from the running csh/tcsh shell in that list and in suggestions, add the interactive block from docs/csh-history-setup.csh to the server user's ~/.cshrc, then start a new shell (or source the profile at an idle prompt). The history popup also provides Copy csh integration setup. The block reserves Ctrl+X Ctrl+R for transferring live history through the existing terminal; imported commands stay in memory and are not added to global Termich history. It opens no extra SSH connection and stores no SSH password or passphrase. Without the integration, search uses commands already recorded by Termich. Internal MC navigation/setup is excluded; ordinary user cd commands remain.


Command-click opens HTTP/HTTPS links in terminal output, including localhost addresses and soft-wrapped URLs. Scrolling up pauses following new output; scroll to the bottom to resume.

With exactly two terminal panes visible, Diff colors matching and differing visible text directly in both panes, aligning content across inserted and deleted lines. It compares current viewports, not entire remote files, and does not send editing commands. The arrow beside Diff provides the color legend and Ignore whitespace. The Termich history popup also offers a manual This connection / All Termich scope switch.
