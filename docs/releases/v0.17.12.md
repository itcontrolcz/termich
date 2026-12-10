# Termich 0.17.12

- Failed connections remain open with their terminal output, a decoded exit status and a Reconnect button instead of flashing closed. Successful exits keep the existing automatic close behavior.
- Fix incorrect exit codes and unreliable reporting of quickly terminated connections.
- Show an error when a terminal program cannot start, instead of leaving an extra application process running.
