# Repository instructions

Read and follow [ROBOTS.md](ROBOTS.md) when editing the changelog or release notes. Public change notes contain only user-facing features, behavior changes and bug fixes; no internal workflow, test, signing or publishing status.

Use `@ViewState` (the alias in `ViewState.swift`) for SwiftUI state. New SDKs also export a `State` macro whose implementation is absent from standalone Command Line Tools; using the distinct wrapper name keeps Homebrew builds compatible without requiring full Xcode.
