# Native architecture

[简体中文](../ARCHITECTURE.md)

The current project is built with `swiftc` and does not contain an Xcode project file.

| File | Responsibility |
| --- | --- |
| `Sources/App.swift` | SwiftUI window, AppKit menu bar, login item, client restart |
| `Sources/Store.swift` | Preference migration, configuration transactions, backups, catalog storage |
| `Sources/ConfigDocument.swift` | Conservative, targeted TOML editing |
| `Sources/LocalEnv.swift` | Codex-scoped environment variables |
| `Sources/Discovery.swift` | URLSession model discovery and catalog generation |
| `Sources/OfficialModels.swift` | Official model discovery |
| `Tests/CoreTests.swift` | Core regression tests |
| `Build.command` | Tests, dual-architecture build, ad-hoc signing |

Complete build verification of the current project before deciding whether to introduce an Xcode project or expand TOML parsing. The historical implementation is retained in `Reference/` and is not a runtime dependency.
