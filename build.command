#!/bin/zsh
set -eu
cd "${0:A:h}"
distribution=false
homebrew=false
if [[ "${1:-}" == '--distribute' ]]; then
  distribution=true
  ./scripts/sign-and-notarize.command --check
elif [[ "${1:-}" == '--homebrew' ]]; then
  homebrew=true
  case "${TERMICH_HOMEBREW_PREFIX:-}" in /opt/homebrew|/usr/local) ;; *) print -u2 'Set TERMICH_HOMEBREW_PREFIX to the Homebrew installation prefix.'; exit 2;; esac
elif [[ $# != 0 ]]; then
  print -u2 'Usage: ./build.command [--distribute|--homebrew]'
  exit 2
fi
mkdir -p .build/cache/clang .build/cache/swiftpm
CLANG_MODULE_CACHE_PATH="$PWD/.build/cache/clang" swift build --disable-sandbox --cache-path "$PWD/.build/cache/swiftpm" -c release
package_root=$(mktemp -d "${TMPDIR:-/private/tmp}/termich-package.XXXXXX")
app_path="$package_root/Termich.app"
mkdir -p "$app_path/Contents/MacOS"
cp -X .build/release/Termich "$app_path/Contents/MacOS/Termich"
cp -X Info.plist "$app_path/Contents/Info.plist"
if $homebrew; then
  /usr/libexec/PlistBuddy -c 'Add :TermichDistributionChannel string homebrew' "$app_path/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Add :TermichHomebrewPrefix string $TERMICH_HOMEBREW_PREFIX" "$app_path/Contents/Info.plist"
fi
mkdir -p "$app_path/Contents/Resources"
ditto --norsrc --noextattr Resources "$app_path/Contents/Resources"
mkdir -p "$app_path/Contents/Frameworks"
ditto --norsrc --noextattr Vendor/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$app_path/Contents/Frameworks/Sparkle.framework"
if $distribution; then
  ./scripts/sign-and-notarize.command "$app_path"
else
  codesign --force --sign - "$app_path/Contents/Frameworks/Sparkle.framework"
  codesign --force --sign - "$app_path"
  codesign --verify --deep --strict "$app_path"
  print 'Local development build: ad-hoc signed, not Apple-notarized.'
fi
output_directory="${TERMICH_OUTPUT_DIR:-${PWD:h}}"
mkdir -p "$output_directory"
ditto -c -k --norsrc --noextattr --keepParent "$app_path" "$output_directory/Termich-0.17.15-macOS-arm64.zip"
ditto --norsrc --noextattr "$app_path" "$output_directory/Termich.app"
print "Done: Termich.app and the verified ZIP are in $output_directory."
