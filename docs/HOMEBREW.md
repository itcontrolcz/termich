# Homebrew source installation

Termich offers two independent distribution options:

| Option | Installation | Updates | Requirements |
| --- | --- | --- | --- |
| App ZIP | Download, extract, move Termich.app to Applications | Sparkle downloads a prebuilt ZIP; macOS can require manual security approval | macOS 13+, Apple Silicon |
| Homebrew source build | Homebrew compiles Termich on your Mac | App runs Homebrew in the background, then offers restart | Homebrew, Swift 5.9+ from Xcode/Command Line Tools, macOS 13+, Apple Silicon |

Neither option is currently Apple-notarized. The Homebrew option uses local compilation; it does not remove quarantine attributes or disable Gatekeeper. Managed-device policies can impose independent restrictions. This is the project's own tap, not a package reviewed or supported by Homebrew/core or Homebrew/cask.

## Install

Install Homebrew using the official instructions at [brew.sh](https://brew.sh/) if needed. Its installer can install missing Apple Command Line Tools through Software Update. A full Xcode installation is not required for Termich; compatible Command Line Tools providing Swift 5.9+ are sufficient.

If Homebrew is already installed and its development tools are current, run:

```sh
brew tap itcontrolcz/termich https://github.com/itcontrolcz/termich
brew trust --formula itcontrolcz/termich/termich
brew install --formula itcontrolcz/termich/termich
```

If Homebrew reports missing tools, run `xcode-select --install` and complete Apple's system installer, then retry. If it reports outdated tools, use **System Settings → General → Software Update** for Command Line Tools, or update an existing full Xcode through the App Store. Homebrew does not manage updates to these Apple tools. They must support the installed macOS version; an old full Xcode can also block installation even when separate Command Line Tools are current. Manual downloads from Apple are a troubleshooting fallback, not the normal Termich installation procedure. See [Homebrew installation requirements](https://docs.brew.sh/Installation) and [common issues](https://docs.brew.sh/Common-Issues).

`brew trust` applies to Homebrew versions that require explicit trust of a third-party formula; older Homebrew versions without this command can omit that line. Trust only this formula rather than the whole tap. The formula pins the source release with SHA-256, compiles the native app, and embeds the existing Sparkle framework. It downloads no Node/Java runtime. Source archives omit stored release ZIPs to keep downloads smaller.

Quit any previously running ZIP copy, then launch:

```sh
termich
```

The app lives at `$(brew --prefix)/opt/termich/Termich.app`. Add an alias to that stable path in Applications or the Dock if desired. Keep the app managed by Homebrew instead of copying an independently updated bundle elsewhere.

## Update from the app

The orange update indicator and release notes are shared by both channels. In a Homebrew build, choose **Update with Homebrew**:

1. The update window explains the source build and starts it only after your click.
2. Termich runs `brew update`, then `brew upgrade --formula itcontrolcz/termich/termich`. It does not upgrade all your installed packages. Homebrew can manage any required dependencies according to its own rules.
3. Output appears in the update window. Running sessions remain open during compilation. A failure shows the log and leaves the current app/sessions running.
4. After the new installed bundle is verified, choose **Restart and Restore Sessions** and confirm the normal restart prompt. A helper waits for the old process to exit and opens the stable Homebrew app path.

Restoration reopens targets, pane layout, focus and linked scrolling if enabled. SSH reconnects and can ask for authentication. Running programs, editor state and unsaved edits cannot survive app restart. Finish work first. Older Cellar files are retained during the in-app update; regular Homebrew cleanup can remove them later.

Homebrew builds do not start Sparkle's binary installer. A missing Homebrew installation or an invalid resulting bundle is an error, never a fallback to overwriting the app with a ZIP.

## Update from a terminal

```sh
brew update
brew upgrade --formula itcontrolcz/termich/termich
```

If Homebrew asks for trust, resolve it explicitly in the terminal. The in-app runner does not use sudo or enter passwords. It reports failures rather than bypassing trust prompts.

## Remove

```sh
brew uninstall --formula itcontrolcz/termich/termich
brew untap itcontrolcz/termich
```

This does not delete Termich profiles, connection history or command history in Application Support.

## Maintainers

`./build.command --homebrew` writes the distribution marker and Homebrew prefix into Info.plist before local signing. `TERMICH_HOMEBREW_PREFIX` must be `/opt/homebrew` or `/usr/local`; `TERMICH_OUTPUT_DIR` chooses the artifact directory. The formula uses its own build directory for output.

After publishing a tagged release, `scripts/update-homebrew-formula.py VERSION` downloads that immutable source archive and updates `Formula/termich.rb` with its hash. The release workflow publishes the new formula and appcast together on main so the app does not advertise an update before its source recipe exists. The private Sparkle signing key remains in the maintainer's Keychain; Homebrew users never need it.
