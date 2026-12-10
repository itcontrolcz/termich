# Termich 0.17.10

- Automatic log highlighting recognizes common and virtual-host HTTP access logs, JSON and quoted key-value User-Agent fields, HTTP User-Agent headers and BSD syslog timestamps. Unknown records retain generic highlighting.
- Adjacent IPv4 or IPv6 addresses alternate between independently configurable colors. Address position does not claim client/server/proxy identity.
- Browser products stand out inside a subdued, readable agent. Declared bots and common automated clients have a separate configurable color. Product versions are no longer treated as IP addresses.
- Soft-wrapped records retain their field context across terminal rows, with bounded analysis of up to 32 rows and 16 KiB per record. Original terminal colors, full-screen programs and copied text are preserved.
- Timestamp colors stay readable against the profile background instead of using near-invisible dark gray. Custom colors remain available.
- Profile editing includes an automatic log recognition switch, agent/bot/address color controls and a live log preview.

Available through the Homebrew source build. Downloadable ZIP updates newer than 0.17.4 await local signing.
