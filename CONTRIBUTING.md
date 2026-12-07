# Contributing

Termich is an open-source project under the MIT license and is in early development. macOS is the only implemented platform.

Build using the instructions in [docs/BUILD.md](docs/BUILD.md). Keep generated app bundles, archives, caches, personal SSH configuration, keys and credentials out of commits. Preserve the stable bundle ID and data path unless a migration is included.

For changes, describe the concrete user-visible behavior and validation. Verify session focus, retained content, shell exits, splits and actual PTY behavior when changing terminal integration. Add matching Czech and English strings and hover help for new controls. Update documentation when changing platform support or known limitations.

Do not broaden linked scrolling into ordinary command broadcasting. Do not claim support for an OS/editor without testing it.
