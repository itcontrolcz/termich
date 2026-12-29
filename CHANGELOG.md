# Changelog

## 0.17.31 — 2026-12-29

- Add a sidebar button to close all ended connections at once. The button appears when ended sessions are present, shows their count, and preserves running connections and command history.
- Fix an application crash when reporting failure to launch the current installation.

## 0.17.30 — 2026-12-23

- Group memory and update controls to the right of toolbar search, separated from SSH and application settings.

## 0.17.29 — 2026-12-21

- Add a sortable connection memory overview showing estimated terminal-buffer RAM, row-index memory, retained row counts and disk history for each open connection. Show application RAM and its lifetime peak separately.
- Refresh the overview only while open, using counters without scanning terminal history.

## 0.17.28 — 2026-12-21

- Show server names in the connections sidebar without the login username. Full user and host details remain available in tooltips and terminal headers; long sidebar labels retain both their beginning and ending.

## 0.17.27 — 2026-12-21

- Drag open connections above or below one another in the sidebar. An insertion line shows the new position; terminal sessions and pane selection stay unchanged.

## 0.17.26 — 2026-12-19

- Fix Homebrew Dock shortcuts appearing as a separate alias icon beside the running application.

## 0.17.25 — 2026-12-19

- Open a searchable command list with Ctrl+R for the current connection; repeated Ctrl+R switches between this connection and all Termich commands, including while typing in the search field.
- Include live csh/tcsh history and full command pipelines in search and suggestions with the optional shell integration.
- Exclude internal MC directory changes and shell setup from history and suggestions, including previously recorded entries.
- Recognize manually started SSH connections, display their server name even with a plain `#` prompt, and restore the local identity after disconnecting.

## 0.17.24 — 2026-12-19

- Keep one running Termich instance across application copies. Reopening activates the existing window; Homebrew Dock links follow the current installation.
- Ctrl+R starts the connected shell’s history search. Repeated presses alternate between shell history and recorded Termich history across connections. Simple remote prompts are supported, and the original draft is restored before inserting a selected command.
- Keep matching Diff lines in their original colors. Exclude MC viewer bars even when F10 does not fit in the pane.

## 0.17.23 — 2026-12-19

- Add in-place Diff for the visible contents of two terminal panes. Match text across inserted or deleted lines, color similarities and differences, and optionally ignore whitespace. MC viewer/editor status bars are excluded.
- Add a manual “This connection / All Termich” scope switch to Ctrl+R history search. Global results show their source connection; each new search defaults to the current connection.

## 0.17.22 — 2026-12-17

- Open web links, including localhost addresses and wrapped URLs, with Command-click. Plain clicks continue selecting text.
- Keep the visible scrollback position when new output arrives. Following live output resumes when scrolling back to the bottom.

## 0.17.21 — 2026-12-17

- Fix Homebrew installation with recent macOS SDKs on Macs that have standalone Command Line Tools instead of the full Xcode application.

## 0.17.20 — 2026-12-16

- Add Ctrl+R command-history search for the current connection, with text filtering, arrow-key selection and insertion without execution. Escape preserves the original draft. Keyboard settings can restore native shell Ctrl+R; full-screen applications keep their own shortcut.

## 0.17.19 — 2026-12-15

- Fix an application crash when opening the MC editor with F4 or inserting terminal lines with unlimited scrollback enabled.

## 0.17.18 — 2026-12-13

- Limit sidebar search to connection names and SSH aliases. Stop repeatedly scanning terminal output and saved scrollback while filtering connections, avoiding excessive CPU and disk activity.

## 0.17.17 — 2026-12-13

- Use Ctrl+C in an ended SSH session to correct the connection target. The picker opens with the previous target filled in; choosing a new target replaces the ended panel, while cancelling preserves its error output.

## 0.17.16 — 2026-12-13

- Keep the active connection visible in the sidebar when switching terminals or reopening the connection list.

## 0.17.15 — 2026-12-11

- Fix overly bright bold white text in MC and other full-screen applications.


## 0.17.14 — 2026-12-11

- Use the classic macOS Terminal ANSI palette for MC and other full-screen applications, with darker blue panels, cyan selection and softer text colors.
- Preserve the last error message and correct exit status from a process that exits immediately.

## 0.17.13 — 2026-12-10

- Extend Fn-drag selections beyond the visible area in the MC editor and viewer. The content scrolls at the top or bottom edge, and copying includes text selected across multiple screens.
- Preserve selected text while MC redraws, including blank lines and Unicode text. Stop selection scrolling when the mouse is released, including releases outside the window.
- Show identical commands only once in suggestions, including commands supplied by both SSH configuration and command history. Commands with different arguments remain separate.
- Show the latest occurrence of each command per connection in history, search results and filtered TXT exports.

## 0.17.12 — 2026-12-10

- Failed connections remain open with their terminal output, a decoded exit status and a Reconnect button instead of flashing closed. Successful exits keep the existing automatic close behavior.
- Fix incorrect exit codes and unreliable reporting of quickly terminated connections.
- Show an error when a terminal program cannot start, instead of leaving an extra application process running.

## 0.17.11 — 2026-12-10

- The font sample directly above the brightness slider now follows the draft profile brightness immediately, including Reset brightness. Previously only the native terminal previews lower in the editor reflected the setting.
- ANSI color swatches in profile previews also reflect the selected brightness. Application controls and terminal backgrounds retain their appearance.

## 0.17.10 — 2026-12-10

- Automatic log highlighting recognizes common and virtual-host HTTP access logs, JSON and quoted key-value User-Agent fields, HTTP User-Agent headers and BSD syslog timestamps. Unknown records retain generic highlighting.
- Adjacent IPv4 or IPv6 addresses alternate between independently configurable colors. Address position does not claim client/server/proxy identity.
- Browser products stand out inside a subdued, readable agent. Declared bots and common automated clients have a separate configurable color. Product versions are no longer treated as IP addresses.
- Keep log highlighting correct across wrapped rows while preserving original program colors and copied text.
- Timestamp colors stay readable against the profile background instead of using near-invisible dark gray. Custom colors remain available.
- Profile editing includes an automatic log recognition switch, agent/bot/address color controls and a live log preview.

## 0.17.9 — 2026-12-10

- Application appearance can be selected independently of the terminal profile, for example Nord controls and a Homebrew terminal. Existing installations continue to follow the terminal profile until another application theme is selected.
- A terminal text brightness slider in the profile editor reduces the intensity of terminal colors from 100% to 40%, with a live preview. It preserves backgrounds, copied text and the application appearance.
- Manually opening SSH inside a local shell now updates the connection label when a complete user@host prompt is observed. Returning to the local prompt restores the local endpoint. Saved connection commands are unchanged.

## 0.17.8 — 2026-12-10

- Homebrew update notifications now follow the Homebrew formula on GitHub and the application version in its pinned source revision. They no longer depend on downloadable ZIP releases.
- Detects a newer Homebrew application already installed on disk while an older instance is still running.
- Show release notes matching the available version. Check silently every five minutes.
- ZIP installations continue to use their existing Sparkle feed and archive signature checks.

## 0.17.7 — 2026-12-10

- Command suggestions now activate with Down. Up/Down navigate the list; Enter inserts the selected suggestion without executing it. Clicking a row selects and inserts it in one action. Tab remains native shell completion.
- Bare domains and subdomains are highlighted, including hosts in access logs. The new Domains and subdomains profile category controls their color and visibility.
- HTTP status codes are colored in response lines, common access logs and status fields: 2xx success, 3xx information/redirects, 4xx warnings and 5xx errors. Unrelated numbers remain unchanged.

## 0.17.6 — 2026-12-10

- Native help tags now use a 200 ms initial hover delay in Termich. Other applications' preferences are unaffected.
- The entire SSH configuration toolbar button is clickable, including the space between its icon and label.

## 0.17.5 — 2026-12-10

- Fix invisible old panel columns leaking into editor clipboard selections after terminal narrowing.

- Modified Home, End, Page Up and Page Down now send the correct xterm key sequences, including Fn-arrow combinations on Mac keyboards.
- Restores Control-Home / Control-End navigation to the beginning and end of files in the MC editor. On compact Mac keyboards, use Control-Fn-Left / Control-Fn-Right.
- Plain Home/End remain line navigation in the editor and file navigation in the MC viewer. Ordinary Option-Left/Right word navigation is unchanged.

## 0.17.4 — 2026-12-10

- Only Command-T opens a new connection. Control-T is passed to the running shell or application, restoring file selection in Midnight Commander.
- Automatic update checks use the original five-minute interval. Fresh metadata requests still bypass stale caches; manual checks remain available at any time.

## 0.17.3 — 2026-12-10

- The update badge now checks for new releases every minute and refreshes when Termich becomes active.
- Metadata requests bypass local and GitHub CDN caches, so the badge no longer lags behind recently published releases.
- Background checks remain silent and preserve terminal focus and active connections.

## 0.17.2 — 2026-12-10

- Command suggestions now follow the cursor row instead of staying at the bottom of the terminal.
- The list opens below the command when space permits, or above it near the bottom edge. It shrinks in small panes and hides when there is no safe space, leaving the full input row visible.
- Includes keyboard selection with Up/Down, Tab to insert the selection, and Escape to return control to the shell.

## 0.17.1 — 2026-12-10

- Use Up and Down to select a command suggestion. The list scrolls to keep the selection visible.
- Tab inserts the selected suggestion without running it. After inserting a suggestion, arrows can select another one and Tab replaces the previously completed suffix.
- Escape closes suggestions and returns arrow keys to native shell history. Full-screen applications retain their own keys.

## 0.17.0 — 2026-12-10

- Choose native shell completion or Termich suggestions in Settings > Keyboard. Native shell completion remains the default.
- Termich suggests local executable names and SSH aliases, including hosts from included SSH configuration files. SSH sessions suggest common commands and commands recorded for the connection.
- Tab inserts a suggestion without running it. Repeated Tab and Shift-Tab cycle suggestions; Escape returns Tab to the shell. Full-screen applications retain their own completion keys.
- Homebrew now adds Termich to the user's Applications folder automatically. Its launcher activates an existing instance instead of always creating another one.

## 0.16.4 — 2026-12-09

- Search SSH configuration contents across all loaded files, including Include files. File names and paths no longer count as matches.
- Show matching lines with their file and line number. Clicking a result opens its file and selects the exact match; Enter and next/previous controls navigate across files.
- Search unsaved editor text and protect edits when opening a result in another file.

## 0.16.3 — 2026-12-09

- Fix F1–F12 from keyboards that do not set the Fn modifier. Send standard terminal function-key and arrow sequences, including modified function keys.
- Restore terminal keyboard focus after closing Settings or the SSH editor.
- Increase high-resolution trackpad responsiveness in mouse-aware applications such as MC without changing local scrollback scaling or adding release momentum. Page-based viewers retain a slower, bounded navigation rate.

## 0.16.2 — 2026-12-09

- Add a visible close button to the SSH editor. Closing unsaved edits offers Save and close, Discard changes, or Cancel.
- Search across SSH configuration file names and contents, including Include files. Highlight matches in the open file and navigate with the arrow buttons, Enter, Command-G and Shift-Command-G. Command-F focuses search.

## 0.16.1 — 2026-12-09

- Open the SSH configuration editor directly from the SSH button in the top toolbar, beside Settings. The editor remains available in Settings → SSH.

## 0.16.0 — 2026-12-09

- Make MC trackpad scrolling follow gesture distance with short, bounded multi-line updates instead of single-step throttling. Stop pending motion on interaction and ignore release momentum in remote applications.
- Export all command-history results matching the current search and connection filter to UTF-8 TXT, across every result page. Large exports run in the background with bounded memory.
- Add Settings → SSH with an editor for ~/.ssh/config and included files. Discover nested Include directives, quoted paths and glob patterns; protect unsaved edits and detect external changes before saving.

## 0.15.5 — 2026-12-08

- Reduce Control-C delay during large or continuously highlighted output. Send the interrupt before repainting and keep input independent of output processing.
- Process output in smaller batches without an artificial pause. Keep recent terminal rows in memory while preserving unlimited older scrollback on disk.

## 0.15.4 — 2026-12-08

- Keep keyboard input and Control-C responsive during continuous terminal output. PTY reads are bounded and no longer overlap; unlimited scrollback uses a faster cache.
- Redesign the Homebrew update window with a small activity indicator, actual operation status, elapsed time, last-output timing and a large selectable build log. Follow or pause output and copy the log without losing your reading position.
- Read the Mac's hostname locally for connection labels without name-service resolution. Explain local-network access when connecting to LAN servers.

## 0.15.3 — 2026-12-08

- Connection rows and pane headers show the reported user/server first, with the path and program beneath. MC no longer hides the endpoint. Original SSH aliases remain searchable and available in tooltips.
- Coalesce fast wheel input, cap application wheel events and stop pending movement on a click or keypress. Remote programs do not receive inertial wheel input after release. Selection edge scrolling also stops if a mouse-up event is lost.
- Preserve standard application color pairs in normal-screen dialogs such as FreeBSD make config, as well as alternate-screen applications. Foreground-only shell output still follows the selected theme.

## 0.15.2 — 2026-12-08

- Fix Up/Down navigation while typing a connection search; keep the editor focused and scroll the selected result into view.
- Preserve normal caret editing and open the highlighted connection with Enter.

## 0.15.1 — 2026-12-08

- Select complete addresses, hostnames, file paths, email addresses and URLs with Fn-double-click, including clicks on punctuation.
- Continue token selection across soft-wrapped rows, preserving hard line breaks and MC mouse controls.

## 0.15.0 — 2026-12-07

- Remove the 500-line limit on terminal history.
- Compact session and history rows and keep copy/insert actions beside each command.
- Autoscroll and extend a selection at the terminal's top/bottom edges.
- Restore native sidebar right-click/Control-click controls and add visibility modes to General settings.
- Add None/Both/Left/Right Option-as-Meta choices in Keyboard settings and the app menu.
- Offer other outdated Homebrew packages with explicit selection and targeted upgrades.
- Add opt-in persistent local signing for Homebrew builds to retain signing identity across updates.

## 0.14.0 — 2026-12-07

- Open command history as a full-size workspace tab alongside connections.
- Filter rows live and highlight matching text; preserve the query when switching tabs.
- Keep searching and browsing large command histories responsive.
- Add optional encryption for the command database and full-text index, with a Keychain key and validated conversion in both directions.

## 0.13.0 — 2026-12-07

- Improve Fn-drag selection when mouse events omit the Fn modifier in MC.
- Add a Homebrew source-build distribution and in-app Homebrew update/restart workflow.
- Highlight available updates with an orange toolbar button, red badge and version label.
- Discover new versions every five minutes and on app activation when automatic checks are enabled.
- Keep update reminders after dismissing the dialog and across launches; clear them after installation.

## 0.12.0 — 2026-12-07

- Add local searchable command history by connection or across all connections, with clipboard copy and insertion without execution.
- Recognize common echoed shell command lines conservatively; provide recording and deletion controls without changing remote shell configuration.
- Restore Option+Left/Right word navigation.
- Select the default local shell first in the new-connection picker and add Ctrl+T alongside ⌘T.

## 0.11.1 — 2026-12-07

- Use Fn-drag on macOS to select and copy text inside mouse-aware applications; Shift gestures remain available to the running application.

## 0.11.0 — 2026-12-07

- Download and install signed updates from the application.
- Show a new-version reminder in the top toolbar without interrupting terminal input.
- View release notes before installing, after updating and from the application menu.
- Optionally reopen SSH/local session targets and restore pane layout, active pane and linked scrolling after updating.
- Preserve reported local working directories; SSH reconnects and running programs or unsaved edits are not restored.
- Fix mouse selection in live output and scrollback, anchor short drags correctly, and support Shift-drag copying inside mouse-aware applications.

## 0.10.3

- Fixed false path highlighting in wrapped encoded/key output.
- Stopped path matches at shell prompt delimiters so adjacent prompts keep their own colors.
- Preserved highlighting for ordinary, partial and relative paths.

## 0.10.2

- Fixed Home/End navigation to the first history row and latest terminal output.
- Linked panes follow history boundary navigation.
- Full-screen applications retain their normal Home/End input, including application cursor mode.

## 0.10.1

- Kept Midnight Commander and other alternate-screen application colors stable when switching terminal themes.
- Separated their ANSI palette and default colors from shell profiles.
- Restored the selected shell palette and highlighting after leaving the application.

## 0.10.0

- Added local automatic output highlighting for statuses, network addresses, paths, URLs and timestamps.
- Expanded long-listing highlighting to file types, permissions, owner/group, sizes and dates.
- Added per-profile groups, colors and custom words/phrases with a real terminal preview.
- Added a highlighter toolbar button and Command-Shift-H to pause highlighting.
- Preserved application-provided colors and excluded alternate-screen applications.

## 0.9.1

- Fixed Option keyboard layout input, including Czech @.
- Fixed copying selected text and Command-C/Command-V handling.
- Added a terminal context menu and bracketed paste support.
- Added client-side blue directory names in recognizable BSD/GNU long listings, including SSH output without server colors.
- Added a Profiles switch for directory highlighting; application colors take priority.

## 0.9.0

- Added a separate zsh prompt picker with Classic, Git and Two lines presets.
- Added selection of installed Oh My Zsh themes.
- Prompt previews use the selected terminal profile and font.
- Prompt changes apply to new local zsh sessions without editing user startup files.

## 0.8.5

- Added Homebrew Soft, with muted green text on a near-black background.
- Added Homebrew Blue, with soft blue text and matching interface colors.

## 0.8.4

- Fixed double-clicking a connection in the New Connection picker.
- Connection rows use the full row width.

## 0.8.3

- Updated app icon artwork to avoid the light surrounding frame on recent macOS versions.

## 0.8.2

- Use the Termich name consistently in the application and saved data.

## 0.8.1 — Termich branding

- Introduce the Termich name and application icon.
- Updated app/window/quit-dialog names and source package.

## 0.8.0

- Bundled Czech/English interface and language selection for next launch.
- Hover help for principal controls.
- Font, size and preview always visible in profile editor.

## 0.7.0

- Linked wheel/trackpad and page navigation for selected visible panes.
- Separate handling for terminal history, mouse-aware applications and full-screen page fallback.

## 0.6.0

- Up to four panes, font selection and custom profile editor.

## 0.5.0

- iTerm2 `.itermcolors` import and refined sidebar/terminal boundary.

## 0.4.0

- Fixed fish keyboard-protocol cursor corruption.
- Built-in color themes and previews.

## Earlier prototypes

- Native shell/SSH terminal, left-side tabs, search, connection suggestions, auto-close on exit and usability fixes.
