# Termich 0.17.8

- Homebrew update notifications now follow the Homebrew formula on GitHub and the application version in its pinned source revision. They no longer depend on downloadable ZIP releases.
- Detects a newer Homebrew application already installed on disk while an older instance is still running.
- Loads release notes from the same source revision. Checks remain silent, run every five minutes and do not execute git or brew in the background.
- ZIP installations continue to use their existing Sparkle feed and archive signature checks.

Available through the Homebrew source build. Downloadable ZIP updates newer than 0.17.4 await local signing.
