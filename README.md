# CodexProviderBar

[English](README.md) | [简体中文](README.zh-CN.md)

A native macOS menu bar app for managing and switching Codex model providers. Discover the models offered by an API-key-based provider, curate your model list, and switch to the corresponding default model without editing configuration files by hand.

Independent community project. CodexProviderBar is not affiliated with OpenAI or any model provider.

## Why use this when Codex already manages model providers?

Codex already supports adding and switching custom providers through desktop **Model Providers & Gateways** settings and CLI `/config`, where available. It also supports configuration profiles, multiple authentication methods, and remote or local model catalogs. For a stable provider or organization-managed gateway, the built-in interface may be all you need.

CodexProviderBar focuses on frequent switching among API-key-based providers on a Mac. Each provider can have its own curated model list and preferred default, managed through a lightweight menu bar interface.

| Workflow | What Codex provides | What CodexProviderBar adds |
|---|---|---|
| Configure a provider | Provider settings, authentication and configuration files | Three inputs: name, Base URL and API key; automatically manages the provider's local `.env` reference |
| Discover and choose models | Built-in models and supported remote or local catalogs | Fetches `/models`, handles common ID-only responses, and lets you search and save only the models you want |
| Switch defaults | Provider and model selection, plus CLI profiles | Restores the saved provider, default model and selected catalog together from the menu bar |
| See the active provider | Codex settings and session controls | An always-accessible menu bar indicator for the current local default provider |
| Make configuration changes | Native configuration loading and validation | Snapshot conflict checks, config backups and undo for the most recent config change |

For example, provider A might expose dozens of model IDs and provider B might offer a different set. Select your favorite models for each and remember a default. When switching, CodexProviderBar restores the provider, model and catalog together. Returning to OpenAI clears the third-party catalog and restores official model discovery.

**Use CodexProviderBar** if you frequently rotate among API-key-based providers, want a curated model picker, or prefer changing your local default from the macOS menu bar.

**Use Codex's built-in settings** if you have one stable provider, use managed organizational configuration, or need native gateway OAuth, credential helpers or other advanced authentication. CodexProviderBar deliberately focuses on the API-key workflow.

Codex remains the inference client. The app shares Codex's configuration files, does not proxy model requests, and does not bypass model availability or organizational policies. Provider changes are local defaults for new sessions; existing conversations do not automatically migrate, and the desktop client may need to be reopened. A model ID returned by `/models` is not proof that the provider supports the Responses API and capabilities required by Codex.

Official documentation: [Connect to a gateway](https://learn.chatgpt.com/docs/enterprise/connect-to-a-gateway), [custom model providers](https://learn.chatgpt.com/docs/config-file/config-advanced#custom-model-providers), and [configuration reference](https://learn.chatgpt.com/docs/config-file/config-reference).

## Features

- Native Swift, SwiftUI and AppKit; no external runtime dependency.
- Add, edit and delete providers; discover, search and select multiple models and choose a default.
- Quick provider switching from the menu bar with coordinated model and catalog updates.
- Built-in OpenAI authentication remains managed by Codex; third-party keys use scoped `.env` and `env_key`.
- Configuration conflict checks, backups and undo.
- Light and dark appearance, Retina support, launch at login, and visible version/build information.

## Requirements

- macOS 13 or later (Apple Silicon or Intel).
- Codex CLI or desktop client installed and configured.
- Xcode or Xcode Command Line Tools for building from source.

## Download and build

Download the latest preview from [GitHub Releases](https://github.com/lesong36/codex-provider-bar/releases). Preview packages are ad-hoc signed; Developer ID signing and Apple notarization are pending. See the [release instructions](Docs/en/RELEASE.md).

### Install and open the DMG

1. Download the `.dmg` from GitHub Releases and double-click it.
2. Quit any older CodexProviderBar instance, drag the app into Applications, then eject the disk image.
3. Open CodexProviderBar from Applications and look for its macOS menu bar item.

If macOS reports an unidentified developer or cannot check the app for malicious software, confirm that the download came from the official project release and that its integrity check passes. Try opening the app, then go to **System Settings → Privacy & Security → Security → Open Anyway** and follow the prompt. The button is usually available for about an hour after the launch attempt.

For damaged-app warnings, disk images that fail to open, or installation errors, see [installation troubleshooting](Docs/en/RELEASE.md#installation-troubleshooting).

To build from source:

```bash
bash Build.command
```

The script runs core, HTTP and RPC tests, builds a universal arm64/x86_64 binary, and verifies the local signature of `build/CodexProviderBar.app`. If your project directory adds incompatible Finder metadata, use a separate local build directory:

```bash
CODEXBAR_BUILD_DIR="$HOME/Library/Caches/CodexProviderBar/build" bash Build.command
```

To build a local test DMG:

```bash
bash Release.command --local
```

## Getting started

1. Quit an older installed version of the utility, place the new app in Applications, and open it.
2. Open **Manage Providers…** from the menu bar.
3. Add a provider with its display name, HTTPS Base URL and API key.
4. Fetch models, select the ones you want, and choose a default.
5. Save or select **Save and Switch**. If Codex Desktop is running, the app requests your permission to quit normally, update the configuration and then reopen the client.

The app follows your macOS preferred language by default and falls back to English if none of your preferred languages is supported. To override it, open the menu bar item and select **Language / 语言 → Follow System / English / 简体中文**. The choice is remembered and takes effect in the app without restarting Codex or changing its configuration. System controls and messages supplied by providers may remain in their original language.

The previous CodexBar application identifier, preference directory and model catalog paths are preserved for compatibility with existing installations.

## Privacy and security

- The repository and installer contain no personal configuration, credentials or usage logs. The app includes no telemetry upload.
- Third-party API keys are stored in plaintext in the Codex user directory's `.env` with owner-only permissions (`0600`). `config.toml` references the variable name. Keep those runtime files private.
- Model discovery sends a Bearer key only to the configured provider. Remote endpoints require HTTPS; redirects and URLs with embedded credentials are rejected.
- Codex handles official OpenAI authentication. The utility does not read or modify `auth.json` or historical conversation databases.
- Snapshot checks detect external configuration changes before writing. Undo restores `config.toml` only; API keys and preferences are not rolled back.
- Generated catalogs include the selected model IDs and conservative metadata, retaining available provider metadata. Real inference compatibility must be verified with the provider and Codex version.

See [security reporting](SECURITY.md) and [Codex compatibility](Docs/en/CODEX_COMPATIBILITY.md).

## Documentation

| Topic | English | 中文 |
|---|---|---|
| Product and workflow | [Product](Docs/en/PRODUCT.md) | [产品定义](Docs/PRODUCT.md) |
| Architecture | [Architecture](Docs/en/ARCHITECTURE.md) | [架构](Docs/ARCHITECTURE.md) |
| Codex compatibility | [Compatibility](Docs/en/CODEX_COMPATIBILITY.md) | [兼容性](Docs/CODEX_COMPATIBILITY.md) |
| Design decisions | [Decisions](Docs/en/DECISIONS.md) | [设计决策](Docs/DECISIONS.md) |
| Development status | [Status](Docs/en/STATUS.md) | [开发进度](Docs/STATUS.md) |
| Roadmap | [Roadmap](Docs/en/ROADMAP.md) | [路线图](Docs/ROADMAP.md) |
| Release | [Release](Docs/en/RELEASE.md) | [发布说明](Docs/RELEASE.md) |
| Security | [Security](SECURITY.md) | [安全说明](SECURITY.zh-CN.md) |
| Changelog | [Changelog](CHANGELOG.md) | [更新日志](CHANGELOG.zh-CN.md) |

## Development and testing

- `Sources/` — native Swift implementation.
- `Tests/` — isolated config, HTTP/RPC and native GUI tests.
- `Reference/v2.0-beta4/` — legacy functional reference; the current app does not depend on its Python code.
- `Docs/` — Chinese documentation; `Docs/en/` contains the English equivalents.

```bash
bash Tests/GUI.command
bash Tests/GUI.command --dark --retina --menu-switch
```

Native core tests, error handling, isolated GUI testing, live provider smoke tests, universal compilation and Rosetta x86_64 regression tests have passed. Testing on physical Intel Macs, additional macOS versions, actual desktop-client restart and notarized distribution remains pending.

## License

[MIT](LICENSE).
