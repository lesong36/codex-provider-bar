# Development status

[简体中文](../STATUS.md)

The current public native Swift preview is [CodexProviderBar 3.0 Alpha 5 (Build 306)](https://github.com/lesong36/codex-provider-bar/releases/tag/v3.0.0-alpha.5). The project was previously called CodexBar, and the native application preserves compatibility with existing configurations. Reference/v2.0-beta4 is the historical Python implementation used as a functional reference.

| Area | Verification status |
| --- | --- |
| Core configuration | CRUD, model catalogs, local environment variables, conflict detection, rollback on failure, undo, and preference migration passed |
| Model discovery | Simulated HTTP Bearer requests, 400/401 responses, secret redaction, redirect rejection, pagination, empty responses, caching, and RPC passed |
| GUI | Adding, saving, selecting models, deletion, directory selection, menu bar (including version display), login items, light and dark mode, and 2× scaling passed |
| Real providers | Official OpenAI discovery, third-party discovery, and short Responses conversations passed. Private test configurations were excluded from the source |
| Compatibility | Two Codex CLI versions, native arm64 tests, Rosetta x86_64 core tests, and Universal binary build passed |
| Distribution | Local DMG, disk image integrity, mounted signature, and architecture verification passed |
| Formal notarization | Pending Developer ID Application signing identity and notarization credentials |
| Additional compatibility | Physical Intel Mac, earlier macOS versions, and an actual desktop client restart remain pending |

## Reproduce verification

```bash
bash Build.command
bash Tests/GUI.command --dark --retina --menu-switch
bash Tests/GUI.command --directory
bash Release.command --local
```

Automated tests use temporary directories and example keys. Source code and examples in the public repository do not require valid account credentials. Real provider compatibility depends on the provider implementation, account, and Codex version. The public preview uses ad-hoc signing and has not been notarized by Apple. The project is licensed under MIT.
