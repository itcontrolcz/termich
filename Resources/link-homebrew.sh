#!/bin/sh
# Link the stable opt path, so the Applications icon survives upgrades.
set -eu
[ "$#" -eq 1 ] || exit 2
app_path="$1"
prefix=$(/usr/libexec/PlistBuddy -c 'Print :TermichHomebrewPrefix' "$app_path/Contents/Info.plist")
case "$prefix" in /opt/homebrew|/usr/local) ;; *) exit 2;; esac
mkdir -p "$HOME/Applications"
link="$HOME/Applications/Termich.app"
target="$prefix/opt/termich/Termich.app"
if [ -L "$link" ]; then
  previous=$(/usr/bin/readlink "$link")
  case "$previous" in "$prefix"/opt/termich/Termich.app|"$prefix"/Cellar/termich/*/Termich.app) /bin/rm "$link";; *) echo "Keeping existing Applications link: $link"; exit 0;; esac
elif [ -e "$link" ]; then
  echo "Keeping existing application: $link"
  exit 0
fi
/bin/ln -s "$target" "$link"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$link" || true

# Normalize Termich Dock bookmarks after the opt symlink moves to a new keg.
"$app_path/Contents/MacOS/Termich" --repair-launcher
