# Third-party notices and assets

## SwiftTerm

SwiftTerm 1.5.1 by Miguel de Icaza and contributors is vendored under its [MIT license](../Vendor/SwiftTerm/LICENSE). The source is included without the unused upstream CLI targets and dependencies.

Local integration changes include process termination, startup directory forwarding, focus/scroll hooks, private keyboard-protocol cursor/SGR guards, clamped legacy mouse coordinates, screen-relative hit testing, mouse-down selection anchors and Fn-drag selection inside mouse-aware applications. The cursor fix corresponds to [upstream PR #500](https://github.com/migueldeicaza/SwiftTerm/pull/500).

## Sparkle

Sparkle 2.10.1 is included as an official binary XCFramework under its permissive license. Its copyright notices and external dependency licenses are preserved in [Vendor/Sparkle/LICENSE](../Vendor/Sparkle/LICENSE). The application also includes notices in `Contents/Resources/ThirdParty`.

## SQLCipher

SQLCipher Community Edition 4.21.0 is vendored as generated C amalgamation under its [upstream license](../Vendor/SQLCipher/LICENSE.md), including the underlying SQLite notices. Source provenance, archive SHA-256 and generation details are in [Vendor/SQLCipher/SOURCE.md](../Vendor/SQLCipher/SOURCE.md). It is statically linked with Apple's system CommonCrypto/Security APIs; users do not install OpenSSL, a database service, Tcl or another runtime. A license copy ships in `Contents/Resources/ThirdParty/SQLCipher-LICENSE.txt`.

## Theme palettes

Built-in palettes are based on their published specifications; Homebrew is a project interpretation of the familiar black/green terminal style.

- [Dracula](https://draculatheme.com/spec)
- [Nord](https://www.nordtheme.com/docs/colors-and-palettes/)
- [Solarized](https://ethanschoonover.com/solarized/)
- [One Dark](https://github.com/atom/one-dark-syntax/blob/master/styles/colors.less)

Users can obtain additional `.itermcolors` files from [iTerm2-Color-Schemes](https://github.com/mbadolato/iTerm2-Color-Schemes/tree/master/schemes). Theme files retain their authors' respective terms.

## Termich icon

The icon concept was generated with imagegen and approved by the project owner. The original PNG and generation prompt are in `Assets`; `Resources/AppIcon.icns` contains macOS icon sizes. The prompt mentions the earlier naming candidate MichTerm; the approved application name is Termich.

## Original project code

Termich's original code is available under the [MIT license](../LICENSE), copyright (c) 2026 ITcontrol. Third-party components and imported themes retain their respective licenses. Copies of the Termich and SwiftTerm licenses are also included in the application's `Contents/Resources/ThirdParty` directory.

## IANA root-zone TLD data

DomainSuffixes.swift contains an offline factual TLD snapshot from https://data.iana.org/TLD/tlds-alpha-by-domain.txt, version 2026121000 (2026-12-10). It is used only for local syntax highlighting; the application does not fetch it or resolve highlighted host names at runtime.
