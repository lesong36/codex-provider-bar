# Product definition

[简体中文](../PRODUCT.md)

CodexProviderBar is an independent macOS menu bar utility for managing model providers. Codex remains the conversation client. Users choose their providers and models, and the application manages the associated configuration.

**Management window.** List providers, retain the built-in OpenAI provider, and add, edit, or remove custom providers. Enter a name, URL, and API key. Discover models, display request status, search, select multiple models, and choose a default. If refresh fails, preserve the existing catalog and display a redacted error. Successful discovery does not establish inference compatibility.

**Menu bar.** A monochrome icon adapted to light and dark mode displays the currently configured provider and provides mouse-driven switching, access to management, undo, and a login item. Switching must avoid interrupting ongoing work. The displayed provider represents the local default configuration. Existing conversations can retain their original models.

**Distribution goals.** Universal binary, no external runtime dependencies, signing and notarization, and clean-machine installation. Keep authentication and management settings focused on the supported workflow.
