# Changelog

[English](CHANGELOG.md) | [简体中文](CHANGELOG.zh-CN.md)

- V1.0 — Configuration switching script and menu bar prototype.
- V1.1 — Application and menu bar icon redesign.
- V2.0 Beta 1 — General-purpose management UI (the previous authentication approach was retired).
- Beta 2 — Simplified configuration and `.env` authentication.
- Beta 3 — Automatic model discovery, selection and default model.
- Beta 4 — Provider endpoint compatibility and HTTP error details; functionality was validated in use.
- V3.0 Native Alpha 1 — Native source delivered before macOS build and physical-machine verification.
- Handoff — Organized project documentation and transferred native and legacy reference source.
- Local development — Established the Git baseline; fixed Swift raw-string delimiters and build signing; native core tests, Beta 4 regression tests and universal-binary ad-hoc signing passed.
- V3.0 Native Alpha 2 (build 302) — Expanded Beta 4 parity testing; fixed configuration undo, failed transaction backups, key updates, legacy directory migration, duplicate models and error redaction. Improved built-in providers and the status menu; verified management, model selection, directory switching and login items on macOS.
- Alpha 2 release preparation — Validated live model discovery and short conversations with OpenAI and three custom providers; added evidence from two CLI versions, a local DMG, and Developer ID/notarization build commands.
- CodexProviderBar 3.0 Alpha 3 (build 304) — Adopted the new name; preserved the application identifier and legacy preference paths for upgrades; audited source and credentials before publication.
- CodexProviderBar 3.0 Alpha 4 (build 305) — Displayed the actual app version and build number in the management window and status menu.
- CodexProviderBar 3.0 Alpha 5 (build 306) — Added English and Simplified Chinese, with a system-language default and a remembered menu bar override.
- CodexProviderBar 3.0 Alpha 6 (build 307) — Restored `ACW` in the menu bar. Added missing reasoning levels for `gpt-6.3-astra` on ACW and repaired incompatible saved defaults.
