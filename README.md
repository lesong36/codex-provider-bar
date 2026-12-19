# CodexProviderBar

A native macOS menu bar utility for managing Codex model providers. Add a provider with its display name, Base URL and API Key, discover models, choose the ones you want, and switch providers and default models together.

CodexProviderBar 是一个原生 macOS 菜单栏工具，用于管理 Codex 的模型供应商、自动发现模型、选择默认模型，以及快速切换供应商。界面目前使用简体中文。

Independent community project. This project is not affiliated with OpenAI or any third-party model provider.

## Features · 功能

- Swift / SwiftUI / AppKit 原生实现，应用运行无需 Python、Homebrew 或其他外部运行时。
- 添加、编辑、删除供应商，通过 `/models` 自动获取模型，搜索、勾选和设置默认模型。
- 菜单栏快捷切换，自动同步供应商、默认模型和本地模型清单。
- 内置 OpenAI 继续使用官方登录；第三方使用 Codex 局部 `.env` 和 `env_key`。
- 读取外部配置修改，提供冲突检查、配置备份及撤销。
- 适配深浅色、Retina，支持开机启动，并在管理窗口和菜单栏菜单显示版本与 Build 号。

## Requirements · 环境要求

- macOS 13 or later (Apple Silicon / Intel).
- Codex CLI or desktop client installed and configured.
- Xcode Command Line Tools or Xcode is needed to build from source.

## Build · 构建

```bash
bash Build.command
```

脚本自动运行核心、网络及 RPC 测试，构建 arm64 与 x86_64 通用二进制，生成 `build/CodexProviderBar.app` 并验证本地应用签名。若项目目录附加不兼容的 Finder 元数据，可将输出指向独立的本机目录：

```bash
CODEXBAR_BUILD_DIR="$HOME/Library/Caches/CodexProviderBar/build" bash Build.command
```

本地测试 DMG：

```bash
bash Release.command --local
```

当前公开预览包使用 ad-hoc 签名，尚未完成 Developer ID 公证。正式分发步骤见 [Docs/RELEASE.md](Docs/RELEASE.md)。

## Using CodexProviderBar · 使用

1. 正常退出旧版工具，将新应用放入 Applications 并打开。
2. 在状态栏打开「管理供应商」。
3. 添加供应商，输入该供应商的名称、HTTPS Base URL 和 API Key。
4. 获取模型，勾选需要的模型，然后选择默认模型。
5. 保存或保存并切换。若正在运行 Codex 桌面客户端，工具会先请求确认是否正常退出并重开。

旧版 CodexBar 的应用标识、偏好目录和既有模型清单目录保持兼容，便于迁移现有用户配置。

## Privacy and security · 隐私与安全

- 不包含账户凭证、用户实际配置、使用日志或遥测上传。
- 第三方 Key 只写入 Codex 用户目录的 `.env`（0600 权限、明文），`config.toml` 只引用变量名；不要分享这些本地文件。
- 仅将 Key 发送至用户指定供应商的模型接口，远程发现必须使用 HTTPS，拒绝 HTTP 重定向和 URL 内嵌凭证。
- OpenAI 官方认证由 Codex 处理；应用不读取或修改 `auth.json`、历史会话数据库。
- 配置快照检查防止覆盖外部修改；撤销仅恢复 `config.toml`。
- 当前默认配置影响新的 Codex 会话；模型清单中存在某个 ID 并不保证该供应商实现了 Codex 所需的 Responses API。

## Development · 开发与测试

- `Sources/` — Swift 原生实现。
- `Tests/` — 隔离配置、HTTP / RPC 和原生界面测试。
- `Reference/v2.0-beta4/` — 旧版功能参考，当前应用不依赖其 Python 代码。
- `Docs/` — 架构、兼容性、开发进度及发布说明。

```bash
bash Tests/GUI.command
bash Tests/GUI.command --dark --retina --menu-switch
```

当前已通过原生核心、异常处理、GUI、真实供应商短对话、双架构编译及 Rosetta x86_64 回归测试。Intel 物理机器、不同 macOS 版本、真实客户端切换重启和正式公证分发继续验收中。

## License

[MIT](LICENSE).
