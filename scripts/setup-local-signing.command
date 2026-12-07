#!/bin/zsh
set -eu
exec /bin/zsh "${0:A:h}/../Resources/setup-local-signing.command" "$@"
