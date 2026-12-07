#!/bin/sh
# Reuse a user-owned signing identity after Homebrew rewrites Mach-O linkage.
set -eu
[ "$#" -eq 1 ] || exit 2
app_path="$1"
identifier=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app_path/Contents/Info.plist")
[ "$identifier" = 'cz.itcontrol.termich' ] || exit 2
configuration="$HOME/Library/Application Support/Termich/local-signing.plist"
identity='-'
if [ -f "$configuration" ]; then
  identity=$(/usr/libexec/PlistBuddy -c 'Print :IdentitySHA1' "$configuration")
  case "$identity" in *[!0-9A-Fa-f]*|'') echo 'Invalid Termich local signing configuration.' >&2; exit 2;; esac
  [ "${#identity}" -eq 40 ] || exit 2
fi
/usr/bin/codesign --force --sign "$identity" "$app_path/Contents/Frameworks/Sparkle.framework"
/usr/bin/codesign --force --sign "$identity" "$app_path"
/usr/bin/codesign --verify --deep --strict "$app_path"
