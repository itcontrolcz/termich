# Updates

Termich embeds Sparkle 2.10.1; no separate runtime or package manager is required. The application uses an HTTPS appcast at `https://raw.githubusercontent.com/itcontrolcz/termich/main/appcast.xml` and downloads signed archives from GitHub Releases. macOS 13+ / Apple Silicon is the currently published platform.

## Distribution channels

ZIP builds use Sparkle binary installation and remain subject to macOS security approval because they are not Apple-notarized. Homebrew source builds use the same release metadata and reminder UI, but run `brew update` followed by a targeted `brew upgrade` instead of starting Sparkle’s installer. See [Homebrew](HOMEBREW.md).

## User behavior

- Manual checks: toolbar update menu, Termich menu and Settings → General.
- Scheduled checks: at launch, when returning to the app and every five minutes while the app is running. Disable them in Settings → General. No push notification service or background daemon is installed.
- Scheduled results show the available version in the toolbar and preserve terminal focus. Clicking the menu brings up the update dialog; installation is never automatic.
- Release notes appear before installation and once after a newly installed build launches. Bundled Czech/English notes are available offline from the application menu.
- Before quitting for installation, Termich asks for confirmation. Cancel preserves running sessions.
- With restoration enabled, a file with permissions 0600 records session targets, reported local directories and pane indexes. On the expected new build only, this file is consumed once and sessions reconnect. It contains no passwords, terminal input, screen contents or replayed commands. SSH uses the existing system client/configuration/agent and may require authentication.
- Live processes and remote editor state do not survive restart. Use a server-side multiplexer independently when persistent remote programs are needed. Linked scrolling and pane layout are restored; file/editor positions are not.
- Failed/cancelled or unrelated updates cannot reopen a stale saved workspace.

## Publish a version

1. Increment both display version and numeric `CFBundleVersion`; keep `cz.itcontrol.termich` stable. Update bundled `Resources/ReleaseNotes/en.md` and `cs.md`, changelog and `docs/releases/vVERSION.md`.
2. Build and verify the app. Package as `Termich.app` using `ditto` so framework symlinks are preserved. Keep all notices in Resources/ThirdParty.
3. Put the ZIP and SHA256SUMS.txt in `release-assets/vVERSION/`. Sign the ZIP locally and save its public signature next to it as `Termich-VERSION-macOS-arm64.zip.sig`. The version-tag workflow verifies it with the embedded public key; the private key stays in macOS Keychain. No Actions secret is needed.
4. For local publishing, generate the appcast with `python3 scripts/update-appcast.py VERSION /path/to/ZIP /path/to/Sparkle/bin/sign_update`. It reads the private signing key from macOS Keychain account `cz.itcontrol.termich.updates`, verifies the generated signature against the public key without reading Keychain again, and preserves older feed entries. Never store/export the private key in the repository or release files. Keep a secure backup through Keychain administration if needed.
5. The tag workflow publishes the release assets first, then generates and pushes `appcast.xml` on main using the supplied public signature. It never needs the private key. Verify the public asset URL, then check for updates from an older test installation. Never advertise an unpublished archive in the live feed.

The initial 0.11.0 app is the bootstrap release. Earlier apps do not contain an updater and need one manual download. Never publish test fixtures or a test feed as the production appcast. HTTP/local networking exceptions are used only by the isolated updater test harness, never by Termich.

Archives use Ed25519 signatures and verification before extraction. Sparkle and its helpers are embedded; the application remains ad-hoc signed and is not Apple-notarized. Do not equate archive signatures with Apple Developer ID signing/notarization.

References: [Sparkle publishing](https://sparkle-project.org/documentation/publishing/), [gentle update reminders](https://sparkle-project.org/documentation/gentle-reminders/).

The appcast is fetched over HTTPS; the archive carries the mandatory Ed25519 signature. Publishing invokes the Keychain-reading signer once per archive. End users are never asked for the developer’s signing key.
