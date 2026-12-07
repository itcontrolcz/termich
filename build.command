#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p .build/cache/clang .build/cache/swiftpm
CLANG_MODULE_CACHE_PATH="$PWD/.build/cache/clang" swift build --disable-sandbox --cache-path "$PWD/.build/cache/swiftpm" -c release
package_root=$(mktemp -d "${TMPDIR:-/private/tmp}/termich-package.XXXXXX")
app_path="$package_root/Termich-0.10.2.app"
mkdir -p "$app_path/Contents/MacOS"
cp -X .build/release/Termich "$app_path/Contents/MacOS/Termich"
cp -X Info.plist "$app_path/Contents/Info.plist"
mkdir -p "$app_path/Contents/Resources"
ditto --norsrc --noextattr Resources "$app_path/Contents/Resources"
codesign --force --sign - "$app_path"
codesign --verify --deep --strict "$app_path"
ditto -c -k --norsrc --noextattr --keepParent "$app_path" ../Termich-0.10.2-macOS.zip
ditto --norsrc --noextattr "$app_path" ../Termich-0.10.2.app
print 'Done: Termich-0.10.2.app and the verified ZIP are in the parent directory.'
