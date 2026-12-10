# Termich 0.17.0

- Choose native shell completion or Termich suggestions in Settings > Keyboard. Native shell completion remains the default.
- Termich suggests local executable names and SSH aliases, including hosts from included SSH configuration files. SSH sessions suggest common commands and commands recorded for the connection.
- Tab inserts a suggestion without running it. Repeated Tab and Shift-Tab cycle suggestions; Escape returns Tab to the shell. Full-screen applications retain their own completion keys.
- Homebrew now adds Termich to the user's Applications folder automatically. Its launcher activates an existing instance instead of always creating another one.

Termich suggestions require a recognized, single-line shell prompt with the cursor at the end of the input. Remote executable lists and remote files remain the shell's responsibility. The feature makes no background SSH connections and installs nothing on the server.
