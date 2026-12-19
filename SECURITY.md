# Security

[English](SECURITY.md) | [简体中文](SECURITY.zh-CN.md)

For a suspected vulnerability, use the repository's private security reporting option when available. Do not include real API keys, access tokens, `auth.json`, `.env` files, personal `config.toml` content, private endpoints or session logs in public issues or pull requests.

API keys are stored in Codex's local `.env` file with owner-only permissions. When CodexProviderBar performs model discovery, it sends the key only to the configured provider's model discovery endpoint; Codex uses the configured credential for inference. Remote model discovery requires HTTPS and does not follow redirects. Built-in OpenAI authentication is managed by Codex itself.

Public test fixtures use synthetic credentials and reserved test domains. Runtime state and build artifacts are excluded from version control.
