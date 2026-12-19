# Development roadmap and acceptance criteria

[简体中文](../ROADMAP.md)

- **M0:** Establish the project baseline and version control.
- **M1:** Check macOS, Xcode, Swift, and Codex versions. Execute `bash Build.command`, record actual build and test results, and fix failures.
- **M2:** Verify provider management against Beta 4, including CRUD, local `.env`, model discovery, search, selection, defaults, switching, undo, preference migration, and login items. Use temporary directories to test external edits, missing catalogs, network failures, invalid keys, HTTP 400, duplicate models, and canceled restarts. Check rejection of unsupported TOML edits and the limitation that undo restores only `config.toml`.
- **M3:** Verify the actual UI, light and dark appearances, Retina displays, menu bar icon, and window layout.
- **M4:** In authorized isolated configurations, verify real provider catalogs and new conversations. Test configuration exchange with the desktop client while preserving session history.
- **M5:** Test different `CODEX_HOME` values, clean and existing configurations, Codex versions, and Apple Silicon and Intel environments.
- **M6:** Developer ID, Hardened Runtime, notarization, stapling, and DMG. Developer credentials are required, and system protections remain enabled.
- **M7:** Review release name, license, secret scanning, documentation, installation, upgrade, and rollback.

M0 and M1 are complete. M2 core equivalence and M3 isolated GUI acceptance have passed. M4 real model discovery and inference have passed for four providers. M5 Rosetta x86_64 regression tests have passed. M6 local DMG generation and verification are complete. Actual desktop client restart, physical Intel verification, notarization, and formal distribution remain pending. See [development status](STATUS.md) for evidence.
