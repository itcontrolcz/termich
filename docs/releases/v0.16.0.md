# Termich 0.16.0

- Make MC trackpad scrolling follow gesture distance with short, bounded multi-line updates instead of single-step throttling. Stop pending motion on interaction and ignore release momentum in remote applications.
- Export all command-history results matching the current search and connection filter to UTF-8 TXT, across every result page. Large exports run in the background with bounded memory.
- Add Settings → SSH with an editor for ~/.ssh/config and included files. Discover nested Include directives, quoted paths and glob patterns; protect unsaved edits and detect external changes before saving.
