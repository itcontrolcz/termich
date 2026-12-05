# Roadmap and limitations

## Implemented

Native macOS terminal, session sidebar, 1–4 panes, linked navigation, SSH suggestions, profiles/fonts, iTerm2 color import, Czech/English and hover help.

## Before public release

- Choose the license for Termich's original code and retain third-party notices.
- Review the repository, documentation, package signing/notarization and release process.
- Test clean installs on supported macOS versions, including Intel if it will be advertised.
- Broaden interactive compatibility tests for shells, IME, accessibility, Unicode and terminal applications.
- Verify ee on FreeBSD; do not describe it as directly tested yet.

## Useful future work

- More configurable cursor style/blink, bounded scrollback and startup working directory.
- Saved workspace layouts and session restoration with explicit behavior.
- Portable profile import/export and additional interface translations.
- Per-profile legacy text encodings when needed; currently UTF-8 only.
- Connection-profile editing and an SSH configuration viewer.
- Optional SFTP and port-forward configuration after the terminal core is stable.
- Performance measurements for startup, idle CPU, memory and large output.

## Cross-platform

Target standalone native packages for macOS, Windows and Linux without separately installed Node, Java or Rust. A shared compiled core is proposed; current SwiftUI/AppKit code is macOS-specific. No Windows/Linux implementation, installers, performance results or test claims exist yet.

## Known limits

- Retained-output search is bounded by the terminal buffer; it is not a permanent archive.
- SSH suggestions parse Host and simple Include patterns, not every OpenSSH quoting/Match rule. System ssh still interprets the actual connection configuration.
- Linked navigation does not guarantee line alignment across different files, wrapping or application layouts.
- Complete compatibility with every Oh My Zsh plugin is not verified.
- iTerm2 import covers color palettes, not all iTerm2 settings.
