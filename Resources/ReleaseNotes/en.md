# Termich 0.14.0

- Command history now opens in the main workspace with its own item in the left panel.
- Search live in the top bar: unrelated rows disappear and matching text is highlighted.
- Browse large histories with indexed background searches and 200-row pages. Copy commands or insert them into the last active terminal without running them.
- Optional **Encrypt local command history** in Settings → General protects commands and the search index. The key stays in this Mac's Keychain. Enabling or disabling encryption converts existing history; searching may be slower.

Encryption is off by default. Commands can contain passwords in their arguments. Close older app copies before enabling encryption; older builds cannot read encrypted history. Losing the Keychain key makes encrypted history unreadable.
