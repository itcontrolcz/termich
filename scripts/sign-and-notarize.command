#!/bin/zsh
# Signs only built artifacts. Credentials and private keys remain in macOS Keychain.
set -eu
identity="${TERMICH_SIGNING_IDENTITY:-}"
profile="${TERMICH_NOTARY_PROFILE:-}"
if [[ "$identity" != 'Developer ID Application: '* ]]; then
  print -u2 'Set TERMICH_SIGNING_IDENTITY to your Developer ID Application certificate name.'
  exit 2
fi
if [[ -z "$profile" ]]; then
  print -u2 'Set TERMICH_NOTARY_PROFILE to an existing notarytool Keychain profile.'
  exit 2
fi
if ! /usr/bin/security find-identity -v -p codesigning | /usr/bin/grep -F -- "$identity" >/dev/null; then
  print -u2 'The selected Developer ID Application identity is unavailable or invalid.'
  exit 2
fi
xcrun --find notarytool >/dev/null
xcrun --find stapler >/dev/null
if [[ "${1:-}" == '--check' ]]; then
  print 'Developer ID identity and notarization tools are available.'
  exit 0
fi
if [[ $# != 1 || ! -d "$1/Contents/MacOS" || "$1" != *.app ]]; then
  print -u2 'Usage: sign-and-notarize.command /path/to/Termich.app'
  exit 2
fi
app_path="${1:A}"
framework="$app_path/Contents/Frameworks/Sparkle.framework"
if [[ ! -d "$framework" ]]; then
  print -u2 'The embedded Sparkle framework is missing.'
  exit 2
fi
# Sign from inside out, preserving upstream helper entitlements. Do not use --deep to sign.
for nested in \
  "$framework/Versions/B/Autoupdate" \
  "$framework/Versions/B/Updater.app" \
  "$framework/Versions/B/XPCServices/Downloader.xpc" \
  "$framework/Versions/B/XPCServices/Installer.xpc"; do
  codesign --force --sign "$identity" --options runtime --timestamp --preserve-metadata=entitlements "$nested"
done
codesign --force --sign "$identity" --options runtime --timestamp "$framework"
codesign --force --sign "$identity" --options runtime --timestamp "$app_path"
codesign --verify --deep --strict --verbose=2 "$app_path"
notary_root=$(mktemp -d "${TMPDIR:-/private/tmp}/termich-notary.XXXXXX")
ditto -c -k --norsrc --noextattr --keepParent "$app_path" "$notary_root/submission.zip"
xcrun notarytool submit "$notary_root/submission.zip" --keychain-profile "$profile" --wait --output-format json > "$notary_root/result.json"
if ! python3 - "$notary_root/result.json" <<'PY'
import json,sys
with open(sys.argv[1]) as file:
    result=json.load(file)
sys.exit(0 if result.get('status') == 'Accepted' else 1)
PY
then
  print -u2 "Apple did not accept notarization. See $notary_root/result.json; no distributable package was produced."
  exit 3
fi
xcrun stapler staple "$app_path"
xcrun stapler validate "$app_path"
codesign --verify --deep --strict "$app_path"
spctl --assess --type execute --verbose=2 "$app_path"
print 'Developer ID signing, notarization, stapling and Gatekeeper assessment passed.'
print "Notarization receipt: $notary_root/result.json"
