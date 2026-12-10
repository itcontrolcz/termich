# Testing

The latest verified macOS source build uses the `--self-test` entry point. Checks use temporary files and isolated preference suites; normal user's shell history and profiles are not used as fixtures.

Coverage includes shell selection and persistence, SSH alias parsing, connection history, pane focus/closure/layout, retained terminal content, font/profile persistence, colors, XML/binary iTerm2 imports, language catalogues, keyboard-protocol cursor regressions, and actual PTY output.

Optional integrations exercise installed fish, Vim, macOS nano/Pico and mc viewer. Fish history uses an isolated fixture. Editor navigation checks compare two temporary configurations and verify unchanged file contents. ee was not installed on the test host.

The optional real upstream color fixture is `work/Dracula.itermcolors` from the iTerm2-Color-Schemes repository. It is not bundled as a dependency. Checks available on a clean machine can differ from the local report because optional editors/fixtures may be absent.

The prior 0.8.0 baseline passed 85 functional checks plus packaged Czech/English/fallback checks. The 0.8.2 branding build is rechecked separately; the current local report is [VERIFICATION.txt](../VERIFICATION.txt). Reports are evidence of the tested environment, not claims about Windows/Linux or all shell plugins.

Prompt integration checks cover real zsh startup order, preserved aliases/history/custom ZDOTDIR, untouched user zshrc, safe Git branch expansion, status colors in an actual PTY, preference persistence, unchanged SSH/other shells, and optional official Oh My Zsh themes.

## Keyboard, clipboard and directory rendering

The self-test exercises Option and Option-Control Unicode input, Control-C, Command-C with a real selection, Unicode paste and bracketed paste. It restores the original pasteboard contents afterward. Directory tests cover BSD/GNU metadata, spaces and Unicode names, ambiguous text, the ANSI palette index, and native bitmap rendering with highlighting enabled and disabled. Highlighting changes display attributes only.

## Automatic output highlighting

The self-test covers status word boundaries, strict IPv4/IPv6 validation, MAC address formats, URLs, paths, timestamps, BSD/GNU listings and Unicode filename ranges. It verifies custom-phrase priority, profile switches and persistence, compatibility with earlier profiles and bounded cache eviction. Native bitmap checks exercise display colors, quick pause, mixed ANSI/plain output, application foreground/background priority, alternate-screen exclusion and unchanged copy text. Repeated rendering must reuse cached analysis.

## Stable application colors

Native bitmap comparisons verify identical alternate-screen rendering across every built-in profile, including ANSI foreground/background, bold, default colors, truecolor and 256-color samples. A real locally installed MC runs with isolated configuration and fixture files; its full rendered screen must remain pixel-identical across profile switches. Returning to the normal screen must restore profile colors without cache leakage.

## Home and End

Synthetic native key events cover dedicated Home/End and translated Fn-arrow characters, exact scrollback boundaries without shell input, linked histories and unchanged unlinked panes. Alternate-screen applications receive normal or application-cursor Home/End sequences.

Path-detection regressions use synthetic encoded fragments followed immediately by a shell prompt. They verify that key-like data is not colored as a path, the prompt working directory is independently recognized, and division operators are left unchanged. No real key material is used in fixtures.

## In-app updater (0.11.0)

Configuration checks reject HTTP production feeds, embedded credentials and malformed public keys. Workspace checks cover duplicate SSH connections, four-pane order, active pane, linked scrolling, local directory, one-time consumption, malformed indexes and stale/cancelled upgrades.

A separate temporary application with its own bundle identifier exercised the real Sparkle download, verification, extraction, installation and relaunch path through a loopback-only test server. Its version changed from 1 to 2. A deliberately modified archive was rejected with an EdDSA validation error and the installed version stayed at 1. The installer callback was observed before `applicationShouldTerminate`, giving the app its workspace-saving opportunity. These fixtures never connect to real SSH servers. The helper handles a relaunch without test arguments cleanly.

The production app has no HTTP/ATS exceptions. Production archives are verified using the public key embedded in Info.plist; no private key is in source, resources or release assets. Test the next published version from an older installed build before announcing a new release. Restoring targets is not a guarantee of reconnecting without SSH authentication and cannot restore running remote programs.

## Command history and navigation (0.12.0)

Checks cover conservative prompt recognition, excluded password/passphrase prompts, leading-space exclusions, persistence, active/all-connection search, literal SQL-safe queries, recording disabled, clearing history, unsubmitted lines, wrapped text, full-screen exclusion and the actual Return observation hook. The database uses isolated test files. Keyboard checks verify Option-arrow word sequences and preserved Czech Option character input. Picker checks put recent SSH ahead of a local shell in history and verify the default shell still appears first; Control-T passthrough and Enter are exercised through native views/events.


## Homebrew distribution

The updater checks use a temporary fake Homebrew executable to verify command order
(`update`, then a targeted `upgrade`), duplicate-run prevention, success detection
and failure handling without changing installed packages.

The public 0.13.0 source formula was installed, upgraded to recipe revision 1,
and reinstalled on macOS 27.2.1 using Xcode/Command Line Tools 27.2. The installed
application passed functional checks, the Homebrew formula test, deep/strict code
signature verification and a Launch Services localization smoke launch.

Homebrew's linkage processing invalidated the original embedded framework seal;
the formula now restores the local signatures after that processing and verifies
the entire bundle. The post-install step uses Homebrew 7's declarative interface
with a compatibility branch for older Homebrew (that branch has not been tested
on an older Homebrew installation).

Previously, Homebrew rejected Xcode 15.0.1 on macOS 27 before compilation even
though a direct Swift build succeeded. This is Homebrew's host-toolchain check;
Termich still declares Swift 5.9 and macOS 13 minimums. Use Apple tools compatible
with the installed macOS and Homebrew.

The full in-app upgrade-to-a-newer-app-build and confirmed relaunch has not yet
been exercised against a second public Homebrew app version. Command ordering,
restart readiness and failures are covered by isolated updater checks. Existing
SSH processes do not survive restart; workspace restoration reconnects targets.


## Command-history workspace and encrypted storage

The history integration fixture migrates 30,000 legacy SQLite commands into the
FTS5 trigram index, tests Unicode case folding, literal wildcard characters,
connection scopes and keyset pagination. It converts the database and index to
encrypted form and back, reopens with the correct key, rejects an incorrect or
unavailable key, checks that fixture text is absent from the encrypted file,
and checks that denying encryption pauses queued recording.

UI-state checks cover history-tab opening/closing without replacing terminal
panes, preserving the query when switching to a connection, and discarding stale
live-search results. Native screenshots use isolated synthetic history data.
Encryption checks inject fixture keys and never access the user's Keychain.


## Selection, sidebar and package-update controls

Native event checks hold a selection beyond the top and bottom edges without
additional mouse events, verify that its original anchor is retained, and verify
that scrolling stops on release, return inside or loss of focus. Fn selection with
mouse reporting remains local. Alternate-screen selection is clamped to available
rows and injects no MC navigation.

Sidebar menu actions use a native NSButton/NSMenu and exercise visibility choices,
main-settings access and left-click. Option/Meta tests cover each side, layout
characters on the unused side, Meta-Control, persistence and existing/new sessions.

A fake Homebrew verifies the update/targeted-upgrade/readonly-outdated sequence,
empty default package selection, parsing of pinned formulae/casks and rejection of
option-like package names. Additional package upgrades pass only selected names.
No test runs upgrades of unrelated real packages.

Two isolated temporary apps, signed with one temporary self-signed identity,
passed deep/strict signature verification and had identical designated requirements
across build changes. The test Keychain and private material were removed. This
verifies signing continuity, not an end-to-end migration of an existing TCC grant.
