#!/bin/zsh
set -eu
cd "${0:A:h}"
distribution=false
if [[ "${1:-}" == '--distribute' ]]; then
  distribution=true
  ./scripts/sign-and-notarize.command --check
elif [[ $# != 0 ]]; then
  print -u2 'Usage: ./build.command [--distribute]'
  exit 2
fi
mkdir -p .build/cache/clang .build/cache/swiftpm
CLANG_MODULE_CACHE_PATH="$PWD/.build/cache/clang" swift build --disable-sandbox --cache-path "$PWD/.build/cache/swiftpm" -c release
package_root=$(mktemp -d "${TMPDIR:-/private/tmp}/termich-package.XXXXXX")
app_path="$package_root/Termich.app"
mkdir -p "$app_path/Contents/MacOS"
cp -X .build/release/Termich "$app_path/Contents/MacOS/Termich"
cp -X Info.plist "$app_path/Contents/Info.plist"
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
ditto -c -k --norsrc --noextattr --keepParent "$app_path" ../Termich-0.11.1-macOS-arm64.zip
ditto --norsrc --noextattr "$app_path" ../Termich.app
print 'Done: Termich.app and the verified ZIP are in the parent directory.'
