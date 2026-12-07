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

Checks cover conservative prompt recognition, excluded password/passphrase prompts, leading-space exclusions, persistence, active/all-connection search, literal SQL-safe queries, recording disabled, clearing history, unsubmitted lines, wrapped text, full-screen exclusion and the actual Return observation hook. The database uses isolated test files. Keyboard checks verify Option-arrow word sequences and preserved Czech Option character input. Picker checks put recent SSH ahead of a local shell in history and verify the default shell still appears first; Ctrl+T and Enter are exercised through native views/events.


## Homebrew distribution

The updater checks use a temporary fake Homebrew executable to verify command order
(`update`, then a targeted `upgrade`), duplicate-run prevention, success detection
and failure handling without changing installed packages.

A source formula installation was attempted locally. Homebrew downloaded and
verified the source archive, but refused the installed Xcode 15.0.1 and Command
Line Tools on macOS 27 before compilation. A complete Homebrew install/upgrade/
relaunch has therefore not been verified on this machine. Use developer tools
supported by both the installed macOS and Homebrew. Direct Swift builds do not
exercise Homebrew's toolchain checks.
