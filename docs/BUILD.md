# Build and packaging

## Requirements

- macOS with Xcode or Command Line Tools providing Swift 5.9 or newer.
- A macOS 13+ deployment target.
- No package downloads: SwiftTerm is vendored in `Vendor/SwiftTerm` and Sparkle in `Vendor/Sparkle`.

## Build

```sh
swift build -c release
```

For a standalone application and ZIP:

```sh
./build.command
```

The script uses project-local build caches, compiles the executable, creates the app in a temporary directory, copies `Info.plist` and `Resources`, signs ad hoc, verifies the signature, and writes the app and ZIP next to the checkout. The icon and Czech/English localization tables must be included before signing.

The generated macOS package needs no separately installed language runtime. macOS frameworks and existing system shells are used. Optional shells such as fish are not bundled.

## Verification

```sh
.build/release/Termich --self-test
```

Run from the checkout so localization fixtures can be found. See [testing](TESTING.md) for optional integration dependencies and the current report.

## Public release preparation

The default script produces a local ad-hoc signature. Use `./build.command --distribute` with a Developer ID Application identity and a notarytool Keychain profile for Apple signing and notarization; see [macOS distribution](MACOS-DISTRIBUTION.md). Termich is MIT licensed. The preview is ad-hoc signed; Apple Developer ID signing/notarization is not yet configured. Release notes and verification of the final downloaded archive are required. No Windows/Linux package is produced by this script. Intel macOS requires its own verified build or a future universal package.

## Documentation screenshots

The app can export real views using synthetic sessions without opening a shell or connecting to a server:

```sh
/path/to/Termich.app/Contents/MacOS/Termich --export-screenshots "$PWD/docs/screenshots" -AppleLanguages '(en)'
```

## Preview publishing

The `v0.17.12` tag triggers `.github/workflows/release.yml`, which verifies the local Ed25519 signature and checksum, attaches the macOS ZIP, and publishes the update feed after the release assets are available from `release-assets/v0.17.12`. It publishes a pre-release using the repository's built-in Actions token. The uploaded binary is a locally verified build, not a Linux-runner compilation. Future releases should use a macOS build/sign/notarize pipeline.

### SSH launch diagnostics

Run the application executable with `--ssh-diagnostic <alias>` to check the native SSH launch path. It observes the connection for three seconds, prints the current terminal output/status, then stops only that diagnostic session. It does not enter a password or run remote commands. Treat the output as local diagnostic data, since it can include host names and key paths. Failed connections in the normal interface preserve their output and offer Reconnect.
