# Build and packaging

## Requirements

- macOS with Xcode or Command Line Tools providing Swift 5.9 or newer.
- A macOS 13+ deployment target.
- No downloaded Swift dependencies: SwiftTerm is vendored in `Vendor/SwiftTerm`.

## Build

```sh
swift build -c release
```

For a standalone application and ZIP:

```sh
./SESTAVIT.command
```

The script uses project-local build caches, compiles the executable, creates the app in a temporary directory, copies `Info.plist` and `Resources`, signs ad hoc, verifies the signature, and writes the app and ZIP next to the checkout. The icon and Czech/English localization tables must be included before signing.

The generated macOS package needs no separately installed language runtime. macOS frameworks and existing system shells are used. Optional shells such as fish are not bundled.

## Verification

```sh
.build/release/Termich --self-test
```

Run from the checkout so localization fixtures can be found. See [testing](TESTING.md) for optional integration dependencies and the current report.

## Public release preparation

The current script produces a local ad-hoc signature. A public macOS release still needs a chosen project license, Developer ID signing/notarization, release notes, and verification of the final downloaded archive. No Windows/Linux package is produced by this script. Intel macOS requires its own verified build or a future universal package.
