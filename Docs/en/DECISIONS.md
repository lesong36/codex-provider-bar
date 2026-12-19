# Architecture decisions

[简体中文](../DECISIONS.md)

- Switch the provider, default model, and local model catalog together to avoid requests to the wrong provider.
- Build a native menu bar application using Swift, SwiftUI, and AppKit, without an external interpreter at runtime.
- Keep provider management to three essential inputs, discover models automatically, and manage the internal model catalog.
- Manage third-party credentials through Codex's local `.env` and `env_key`. Built-in OpenAI continues to use official authentication.
- Use snapshot checks, a mutual exclusion lock, atomic replacement, and backups when editing configuration. Reject edits to complex TOML structures that cannot be handled safely.
- Send the Bearer API key only to the provider selected by the user for HTTPS model discovery. Reject redirects.
- Preserve the previous configuration directory and application identifier so existing CodexBar users can upgrade.
