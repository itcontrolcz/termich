# Termich 0.17.12

- Failed connections remain open with their terminal output, a decoded exit status and a Reconnect button instead of flashing closed. Successful exits keep the existing automatic close behavior.
- Register the process exit handler before activating the monitor, and set the child PID before monitoring. Decode POSIX wait status correctly instead of presenting it as an exit code.
- A failed exec now terminates only the child with status 127 and an error message rather than returning into the forked application. Failure to create a PTY is also reported.
- Session lifecycle events log a session ID, connection kind and exit status; terminal output, credentials and key contents are not logged.

Available through the Homebrew source build. Downloadable ZIP updates newer than 0.17.4 await local signing.
