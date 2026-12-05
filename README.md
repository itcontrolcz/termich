<p align="center"><img src="Assets/AppIcon-source.png" width="112" alt="Termich icon"></p>

# Termich

A fast, native terminal by **ITcontrol**, built for working with several local and SSH sessions side by side.

**Current version: 0.8.1 · macOS 13+ · Apple Silicon build verified.** Windows and Linux are planned, not implemented. End users do not need Node.js, Java, Python, Homebrew, or Rust to run the macOS app.

[Česky](docs/README.cs.md) · [User guide](docs/USAGE.md) · [Build](docs/BUILD.md) · [Architecture](docs/ARCHITECTURE.md) · [Roadmap](docs/ROADMAP.md)

## Features

- A left session list with pinned, click-to-show, and auto-hide modes.
- Separate searches for open sessions and active terminal output.
- One to four live panes: two side by side, three columns, or a four-pane 2×2 grid.
- Linked scrolling for selected visible panes, without broadcasting typed commands.
- Local shells and system OpenSSH; connection suggestions from app history and `~/.ssh/config`.
- A configurable default shell: sh, bash, zsh, csh, tcsh, and fish when installed.
- Editable color profiles, font family, size, cursor color, selection, and all 16 ANSI colors.
- Six built-in themes and `.itermcolors` import, including sRGB and Display P3 conversion.
- Czech and English interfaces and hover help.
- Automatic tab removal when a session exits.

## Get started

For developers on macOS, with Xcode or Swift 5.9+ Command Line Tools installed:

```sh
./SESTAVIT.command
```

This creates a standalone `Termich-0.8.1.app` and ZIP next to the repository directory. The script uses the vendored SwiftTerm source and requires no package downloads. The local build has an ad-hoc signature; public distribution still needs Apple signing/notarization.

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

## Compatibility with earlier builds

Termich was previously called GreenTerm. The bundle identifier `local.greenterm.app` and `~/Library/Application Support/GreenTerm` remain unchanged to preserve profiles, preferences and connection history. Quit earlier running builds before opening Termich to avoid selecting an older application instance.

## Project status and licensing

This is an early development version. Review the [known limitations](docs/ROADMAP.md) before relying on unverified workflows. A license for Termich's own code has not been selected yet; choose one before opening the repository publicly. SwiftTerm retains its MIT license. See [third-party notices](docs/THIRD_PARTY.md).

[Verification](docs/TESTING.md) · [Security notes](docs/SECURITY.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)
