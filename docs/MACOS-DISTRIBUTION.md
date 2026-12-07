# Apple signing and notarization

The currently published 0.12.0 preview has an ad-hoc signature and is not Apple-notarized. macOS can block first launch and require an administrator to approve it. Sparkle archive signatures protect updates but do not replace Apple Developer ID signing or notarization.

## Required account setup

1. Check membership at [Apple Developer Account](https://developer.apple.com/account/). Public distribution outside the Mac App Store needs an active Apple Developer Program membership for a Developer ID certificate. Joining a program or accepting agreements is a separate owner action.
2. The account holder creates a **Developer ID Application** certificate in Xcode → Settings → Accounts → Manage Certificates, or the developer account. Keep its private key in macOS Keychain. An Apple Development certificate does not replace Developer ID Application.
3. Configure notarization credentials with `xcrun notarytool store-credentials Termich`. Enter the account details interactively; never put passwords, API keys or private certificates in the repository. See Apple's current account authentication options before creating credentials.
4. Check availability with `security find-identity -v -p codesigning`.

## Build for distribution

```sh
export TERMICH_SIGNING_IDENTITY='Developer ID Application: Your Name (TEAMID)'
export TERMICH_NOTARY_PROFILE='Termich'
./build.command --distribute
```

The distribution path refuses to proceed if the Developer ID identity or profile name is missing. It signs Sparkle helpers, XPC services, framework and the app from inside out with secure timestamps and Hardened Runtime. Helper entitlements are preserved; the main app does not disable library validation. It submits a temporary ZIP, requires an Accepted notarization result, staples and validates the ticket, and checks Gatekeeper before creating the final downloadable ZIP. Failure never falls back to an ad-hoc distributable.

The final ZIP is created **after** stapling. Only then create its Sparkle Ed25519 signature, checksum and release assets. Any signing, stapling or repackaging changes the ZIP and requires a fresh Sparkle signature. Keep the existing bundle identifier and Sparkle public key stable. Publish as a new version with a new numeric build; do not silently replace an already released ZIP under an old signature.

Normal `./build.command` remains available for local development and explicitly reports that the result is not notarized. The distribution script has been syntax checked and its missing-certificate failure path checked, but it cannot be tested end to end until a real Developer ID identity and notarization credentials are available.

A notarized app can still show the normal first-launch downloaded-app confirmation. It should not require the unsafe-app administrator override shown for an untrusted build. Organization/device policy can add independent restrictions.

References: [Apple Developer ID](https://developer.apple.com/developer-id/), [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), [Sparkle distribution](https://sparkle-project.org/documentation/).
