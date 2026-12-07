#!/bin/sh
# Wait for the confirmed application shutdown, then open the current Homebrew app.
set -eu
[ "$#" -eq 2 ] || exit 2
case "$1" in ''|*[!0-9]*) exit 2;; esac
case "$2" in /opt/homebrew/opt/termich/Termich.app|/usr/local/opt/termich/Termich.app) ;; *) exit 2;; esac
attempt=0
while kill -0 "$1" 2>/dev/null; do
  attempt=$((attempt + 1))
  [ "$attempt" -lt 300 ] || exit 1
  sleep 0.2
done
exec /usr/bin/open -n "$2"
