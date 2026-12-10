# User guide

## Sessions and panes

Use **Command-T** or the plus button to choose a local shell or SSH target. Suggestions combine application connection history, installed shells, and aliases from `~/.ssh/config`. A new `user@host` can be entered directly. Double-click a suggestion or select it and press Enter.

**Command-N** opens the default local shell. The layout menu offers 1–4 panes; **Command-D** toggles one and two. Three panes use columns; four use a 2×2 grid. Reducing the pane count keeps hidden sessions running. Selecting a session replaces the focused pane, or focuses it if already visible. New connections open in the focused pane.

Click anywhere in a session row to select it; the separate cross closes it. Running-session closure asks for confirmation. A shell or SSH exit automatically removes its session.

## Sidebar and search

Right-click the sidebar icon for always visible, show on click, or auto-hide. In click mode selecting a session keeps the list open. Auto-hide opens at the left edge and closes when leaving the list.

The sidebar search matches session names, targets and retained output. The top field, next to the magnifier, searches only the focused terminal. **Command-F** opens its result panel. Results are matching lines from retained output, with up to 200 lines displayed; it is not an unlimited output archive.

## Linked scrolling

Select at least two visible panes using the chain icons in their headers, or use the toolbar chain menu to link all visible panes. Wheel, trackpad and Page Up/Down navigation are shared with selected visible panes. The menu also provides page navigation and unlink actions.

- Ordinary output such as `cat` uses equal row deltas in terminal history.
- Applications reporting mouse support receive wheel reports at corresponding relative positions.
- Full-screen applications without mouse reporting receive Page Up/Down. Wheel fallback is rate-limited to avoid excessive paging.
- Dragging a terminal scrollbar links only scrollback history, not editor file positions.
- Normal typing, commands, and other keys are not broadcast. Hidden and closed sessions receive no shared scroll input.

This is navigation linking, not a file-aware diff. Wrapping, headers, document boundaries and application bindings can affect alignment. Vim, macOS nano/Pico and mc viewer were tested on temporary files without changing contents. FreeBSD ee is expected to use standard page keys, but was not tested directly. Programs using neither mouse reporting nor an alternate screen are treated as ordinary terminal history.

## Profiles, fonts and themes

Open settings with **Command-comma** or the gear. Under **Profiles**, choose a theme, import an `.itermcolors` file, or open **Edit profile**. Font and size are always visible at the top of the editor and saved in the profile. A font preview updates while editing. Saving applies the profile; Cancel discards the draft.

Built-in profiles are copied when edited. Custom/imported profiles are updated. The editor exposes foreground, background, sidebar, accent, cursor, selection and 16 ANSI colors. Changing profiles preserves running processes and retained output.

Import accepts complete iTerm2 RGB palettes in XML or binary plist form. sRGB, Calibrated and Display P3 are supported; P3 is converted to sRGB. Fonts, background images, transparency and iTerm2 application preferences are not imported. Removing an imported profile preserves its original file.

## Shell, language and credentials

**Shell** selects the installed default shell for startup and new local panes. Missing shells are disabled; a saved unavailable shell falls back to the system shell. Existing sessions keep their shell. Existing zsh/Oh My Zsh configuration is loaded by the actual shell; the app does not install plugins or shells.

**General → Language** offers system default, Czech and English. Restart after changing it. Hover over controls for help.

SSH uses system OpenSSH, including its identity paths, agent, ProxyJump and host-key checks. Remote shells are selected by the server. Termich does not store SSH passwords or copy private keys into profiles.

## Free themes

Termich imports free themes in the iTerm2 `.itermcolors` format, including the [iTerm2-Color-Schemes collection](https://github.com/mbadolato/iTerm2-Color-Schemes/tree/master/iterm2). Download the `.itermcolors` file and import it in Settings → Profiles. This is format compatibility, not support for every theme format or shell prompt plugin.

## Prompt styles

**Settings → Prompt** selects the zsh prompt independently of the color profile. **Shell configuration** preserves your current setup. **Classic** colors the user and working directory. **Git** adds a branch name; **Two lines** moves the command to the next line. A failed command changes the prompt arrow to red. The built-in presets need no additional software; Git information is shown only when a usable Git installation is available.

Choices apply to newly opened local zsh sessions. They do not change running sessions, SSH server settings, fish, bash or csh. A **Use zsh** button is shown if another local default shell is selected.

Termich loads the user's startup files in the normal order and stores its own small startup wrappers in `~/Library/Application Support/Termich/ShellIntegration/v1`. It does not rewrite `~/.zshrc`. Custom `ZDOTDIR` locations are honored and restored before interactive work begins.

If Oh My Zsh exists in `~/.oh-my-zsh` or the inherited `ZSH` directory, installed standard and custom themes appear in the picker. The theme is loaded for that Termich session only. Some themes need a Nerd Font, which can be chosen in the profile editor. Their exact appearance is controlled by the original theme rather than the built-in preview. Termich does not install or update Oh My Zsh.

## Selecting and copying text

Drag with the mouse to select text, then press **⌘C** or right-click and choose **Copy**. Double-click selects a word; triple-click selects a line. Selection works in live output and in scrollback history.

Hold **Fn** and double-click to select a complete IP address, hostname, path, email address or common URL, including clicks on dots and other internal separators. Selection follows automatic line wrapping but stops at a hard line break.

Inside mouse-aware programs such as MC, hold **Fn** while dragging to select terminal text. Ordinary clicks remain available to the program. **⌘V** pastes text, while **Ctrl+C** remains the terminal interrupt. Copy preserves the original plain text; automatic color highlighting does not change it.

## Terminal output scrollback

Terminal output has no configured line-count limit. Older rows are paged to a private, session-only disk file with a bounded cell cache; scrolling, selection, search and resizing can read them back. Lightweight row metadata stays in memory. Available disk space and memory remain physical limits. If disk writes fail, Termich keeps retained cells in memory rather than dropping the oldest output.

The temporary file is opened with owner-only permissions and immediately unlinked, so it is removed automatically when its last handle closes. It is not a transcript saved across application restarts. Closing a terminal session, explicitly clearing scrollback or resetting the terminal can remove its output. Full-screen programs keep their normal alternate-screen behavior. Output already discarded by an earlier build cannot be recovered.

## Command history

Open the toolbar clock icon or **⌘⇧R**. History opens as a full-size tab in the main workspace and appears in the left list. Switching back to a connection preserves its search text and leaves the shell running. Closing the history tab does not close a connection.

Type in the top search field (or press **⌘F**) to filter results as you type; matching text is highlighted. **All sessions** searches across targets; turn it off for the last active connection. Commands use readable monospaced text with wrapping for long lines. **Copy** writes a command to the clipboard. **Insert into Terminal** switches back to the last active connection and inserts it at the cursor without pressing Enter. **Older/Newer** browses 200-row pages; the stored database has no automatic age/count deletion.

Searches and indexing run on a serial background worker. FTS5 trigram indexes support literal substring searching from three characters; one- and two-character queries scan matching rows in the background. Typing is debounced and stale queries are discarded. The result-page cache is limited to 32 entries/about 8 MiB and SQLite's page cache to 8 MiB, rather than loading the entire history into the interface.

Termich records recognized, visible shell command lines when Return is pressed and the terminal receives their echoed submission. It does not record raw keystrokes or hidden password/passphrase input. It skips alternate-screen/mouse-aware programs, unrecognized prompts, lines longer than 16 KiB, and commands starting with a space. Common `user@host` prompts are supported; arbitrary/custom/multiline prompts and commands submitted by multiline paste may be skipped. This is a conservative command recognizer, not an authoritative audit log of every server-side command.

Recording starts when enabled; existing remote history is not imported. Commands and arguments may contain sensitive text. Turn recording off in **Settings → General** use a leading space for a private command, or delete local history with confirmation. Data remains in `~/Library/Application Support/Termich/command-history.sqlite`, with file permissions 0600, and is never part of GitHub releases. SQLCipher Community Edition is built into the native app; there is no additional database service or language runtime to install.

### Optional history encryption

In **Settings → General**, enable **Encrypt local command history**. Encryption is off by default. Enabling or disabling it converts existing records and the full-text index on the background worker, validates the converted database, then atomically replaces the original. A conversion failure keeps the original database and pauses recording; it does not silently continue writing unencrypted records. Resolve the error and retry the switch. Searching may be slower with encryption.

The random database key is stored in this Mac's Keychain, not in the database, preferences or GitHub. If Keychain is locked, access is denied or the key is lost, the encrypted database cannot be read; Termich does not create an unencrypted replacement. Moving the database to another Mac without its key will not make it readable. Encryption protects stored data, not commands displayed in the unlocked application or copied to the clipboard. It cannot retroactively erase plaintext copies in existing backups, filesystem snapshots or previously freed disk blocks. Close older Termich copies before enabling encryption; older builds cannot open encrypted history.

Unencrypted mode retains file permissions 0600, but its commands and search index can be read by anyone who obtains the database. A password embedded in an ordinary command argument may be recorded. Hidden password prompts are excluded; a leading space skips a recognized command. Use the recording toggle or clear history when appropriate.

Remote shell history is separate and depends on the remote shell's history configuration and shutdown behavior. Use `exit`/`logout` to let a remote shell finish normally; closing a live PTY terminates the session and does not guarantee that the server shell writes its history. Termich's local history persists independently and does not modify remote configuration files.

**Option+Left / Option+Right** send standard backward/forward word sequences. **⌘T** open the connection picker, with the configured default local shell selected first. Press Enter to open it; typing a query filters the choices as before.

## Keyboard and selection

**Settings → Keyboard → Use Option as Meta** offers None, Both, Left only or Right
only. The same choice is available in the app's Keyboard menu and applies to open
and new sessions immediately. Meta sends Escape followed by the unmodified key;
Control combinations preserve their control byte. An unused Option side still
produces keyboard-layout characters. Option-arrow word navigation remains enabled.

Dragging a text selection into the top/bottom edge of a terminal automatically
scrolls its available scrollback and extends the selection. Moving farther outside
the edge increases the speed. Returning inside, releasing the mouse or leaving
the terminal stops the timer. Fn-drag works with mouse reporting enabled without
sending selection input to the running application. A full-screen alternate
buffer has no hidden scrollback to select; this does not page through files or
panels inside MC, vim or another program.

The left session list and command-history rows use a compact layout. History's
copy/insert icons retain tooltips and accessibility labels. Right-click (or
Control-click) the sidebar icon for visibility modes, or use **Settings → General
→ Sidebar behavior**.

## Connection labels and scrolling

The primary session label is the endpoint reported by a structured terminal title (for example `mc [user@host]:/path`) or an OSC 7 directory report. The path and program are secondary. If no host has been reported, the saved connection alias remains primary. A program-only title retains the last reported endpoint; the next host report replaces it. These are display hints from the shell/program, not a separate verification of SSH identity. They do not change connection arguments, history grouping or saved reconnect targets. Tooltips include the full details and original connection alias.

Wheel updates are coalesced with one bounded pending update, rather than queued as many synthetic events. Click or press a key to cancel pending wheel motion. Local scrollback can use macOS momentum; terminal applications receive bounded direct input without release momentum. Edge scrolling for a text selection stops on mouse release even if the corresponding event is lost.

Explicit foreground/background color pairs use the standard application palette in normal-screen dialogs, including make config. Alternate-screen programs retain their application palette, and foreground-only shell colors use the selected profile.

## Large output and local-network prompts

PTY output is processed in bounded, non-overlapping reads so keyboard events can run between batches. Control-C follows the ordinary terminal path to the foreground program; it does not close the connection. Already displayed scrollback remains retained without a configured line-count limit.

Connection-label comparisons read the kernel hostname directly, without resolving the Mac's network name. macOS can still request local-network permission when SSH or a command connects to a server on your LAN. The permission belongs to the responsible app, including its child commands; a remote MC program does not itself need discovery access on your Mac. See [Apple's local network privacy documentation](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy).

### MC file navigation

In the MC viewer, Home/End go to the start/end of the file. In the MC editor, Home/End move to line boundaries; Control-Home/Control-End go to file boundaries. On compact Mac keyboards, use Fn-Left/Fn-Right for Home/End and Control-Fn-Left/Control-Fn-Right for file boundaries. Page Up/Down and their modified variants are passed to the application.

### Termich command suggestions

Choose Termich suggestions in Settings > Keyboard. Typing shows possible completions without selecting one. Down enters the list at the first row; Up/Down select a row. Enter inserts that row into the terminal and closes the list, without submitting the command. A further Enter runs it. One mouse click selects and inserts a row. Tab and Shift-Tab remain with the shell; Escape dismisses the list.

### Domains and HTTP status colors

Domains and subdomains in plain output are colored using the Domains and subdomains category in the profile editor. HTTP response/access-log/status fields use the existing success (2xx), information (1xx/3xx), warning (4xx) and error (5xx) profile colors. Existing program colors take priority. HTTP matching does not color unrelated bare numbers. The offline domain matcher validates known TLDs and skips ambiguous common file extensions when used as simple file names.

### Update notification sources

Homebrew installations compare the running build with the Homebrew formula on GitHub and Info.plist at that formula's pinned source revision. A source build can be announced before a downloadable ZIP exists. Release notes are read from the same revision. A newer Homebrew app already installed locally is also announced to an older running instance. Automatic checks run every five minutes, and the menu offers a manual check. ZIP installations use the signed Sparkle appcast as before.
