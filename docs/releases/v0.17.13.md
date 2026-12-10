# Termich 0.17.13

- Extend Fn-drag selections beyond the visible area in the MC editor and viewer. The content scrolls at the top or bottom edge, and copying includes text selected across multiple screens.
- Preserve selected text while MC redraws, including blank lines and Unicode text. Stop selection scrolling when the mouse is released, including releases outside the window.
- Show identical commands only once in suggestions, including commands supplied by both SSH configuration and command history. Commands with different arguments remain separate.
- Show the latest occurrence of each command per connection in history, search results and filtered TXT exports.
