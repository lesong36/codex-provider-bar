# Codex compatibility

[简体中文](../CODEX_COMPATIBILITY.md)

See the official [custom model provider configuration](https://learn.chatgpt.com/docs/config-file/config-advanced#custom-model-providers) and [gateway connection instructions](https://learn.chatgpt.com/docs/enterprise/connect-to-a-gateway), which include the native Model Providers settings. Check the documentation and behavior for the installed version, particularly `.env` loading, the Responses API, model catalog format, and App Server interface.

The default configuration root is `~/.codex`. `CODEX_HOME` and existing saved directory preferences are supported. `config.toml` contains provider definitions and the selected `model_provider`, `model`, and `model_catalog_json`. The value referenced by `env_key` is stored in `.env` as plaintext with permission mode 0600. The application does not read or write `auth.json` or the session database. It generates the model catalog automatically and restores official model discovery when switching back to built-in OpenAI.

Third-party model discovery requests `/models` under the configured Base URL, using a Bearer API key. It supports the native `models`/`slug` and OpenAI-style `data`/`id` response formats. Use the valid Base URL documented by the provider. API keys must never be forwarded to other domains. A returned model ID alone does not establish Responses API compatibility.

Provider switching updates the active model and `model_catalog_json` together to avoid sending an unsupported model ID to another provider. Actual compatibility should be checked against the installed Codex and provider versions.

When ACW (`api.aicodewith.ai`) does not advertise reasoning levels for `gpt-6.3-astra`, the app adds `low`, `medium`, `high`, `xhigh`, and `max`. Saving ACW or switching back to it upgrades an existing catalog. When Astra is the default model, the app keeps a supported saved effort or uses the model default (`medium` for the fallback). No levels are inferred for other gateways or models.

The desktop client and this application share configuration. Real-time synchronization and automatic switching of existing conversations cannot be assumed. Using the App Server configuration interface is a possible future improvement, and is not a confirmed architectural requirement.
