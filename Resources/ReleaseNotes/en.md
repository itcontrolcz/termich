# Termich 0.15.4

- Keep keyboard input and Control-C responsive during continuous terminal output. PTY reads are bounded and no longer overlap; unlimited scrollback uses a faster cache.
- Redesign the Homebrew update window with a small activity indicator, actual operation status, elapsed time, last-output timing and a large selectable build log. Follow or pause output and copy the log without losing your reading position.
- Read the Mac's hostname locally for connection labels without name-service resolution. Explain local-network access when connecting to LAN servers.
