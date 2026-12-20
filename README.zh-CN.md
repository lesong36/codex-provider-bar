# CodexProviderBar

[English](README.md) | [简体中文](README.zh-CN.md)

一个原生 macOS 菜单栏应用，用于管理和切换 Codex 模型供应商。自动发现 API Key 供应商支持的模型，筛选所需模型，并切换到对应的默认模型，无需手动编辑配置文件。

本项目由社区独立开发，与 OpenAI 及其他模型供应商没有从属关系。

## Codex 已有 Model Providers，为什么还需要这个应用？

Codex 已经提供原生供应商管理。在功能可用的情况下，你可以通过桌面端 **Model Providers & Gateways** 设置或 CLI 的 `/config` 添加和切换供应商。Codex 也支持配置 Profile、多种认证方式，以及远程或本地模型清单。对于长期使用单一供应商或组织统一管理的网关，直接使用原生设置通常已经足够。

CodexProviderBar 专注于在 Mac 上频繁切换多个使用 API Key 的供应商。每个供应商可以拥有独立的精简模型清单和常用默认模型，通过轻量的菜单栏界面进行管理。

| 使用场景 | Codex 原生能力 | CodexProviderBar 提供的增值 |
|---|---|---|
| 配置供应商 | 供应商设置、认证方式及配置文件 | 只需填写名称、Base URL、API Key，自动管理供应商的局部 `.env` 引用 |
| 发现和选择模型 | 内置模型以及支持的远程或本地清单 | 请求 `/models`，兼容常见的仅返回模型 ID 的格式，并支持搜索、勾选及保存所需模型 |
| 切换默认配置 | 供应商切换、模型选择和 CLI Profile | 从菜单栏同时恢复已保存的供应商、默认模型和已选清单 |
| 查看当前供应商 | Codex 设置及会话控制 | macOS 菜单栏随时显示当前本地默认供应商 |
| 管理配置变更 | Codex 原生配置读取与校验 | 提供配置快照冲突检查、备份，以及最近一次配置修改的撤销 |

例如，供应商 A 提供几十个模型 ID，供应商 B 提供完全不同的模型。你可以分别勾选常用模型，并为每个供应商保留一个默认模型。此后从菜单栏切换时，工具同时恢复对应供应商、默认模型和清单。切回 OpenAI 时会清除第三方模型清单，恢复官方模型发现机制。

**适合使用 CodexProviderBar 的情况**：你经常在多个 API Key 供应商之间切换，希望精简模型列表，或者希望直接从菜单栏改变本地默认配置。

**适合直接使用 Codex 原生管理的情况**：你长期使用单一供应商，配置由组织统一管理，或者需要原生网关 OAuth、凭证助手等高级认证能力。CodexProviderBar 专注于 API Key 使用流程。

实际推理仍由 Codex 完成。应用共享 Codex 配置文件，不代理模型请求，也不绕过供应商模型可用性或组织管理策略。切换影响新会话的本地默认配置，已有会话不会自动迁移，桌面客户端可能需要正常退出后重新打开。`/models` 返回模型 ID 只代表供应商提供该模型，实际使用仍需供应商实现 Codex 所需的 Responses API 和模型能力。

官方文档：[连接模型网关](https://learn.chatgpt.com/docs/enterprise/connect-to-a-gateway)、[自定义模型供应商](https://learn.chatgpt.com/docs/config-file/config-advanced#custom-model-providers)、[配置参考](https://learn.chatgpt.com/docs/config-file/config-reference)。

## 功能

- Swift、SwiftUI、AppKit 原生实现，运行无需外部依赖。
- 添加、编辑、删除供应商，获取模型、搜索、多选及选择默认模型。
- 菜单栏快捷切换，同步更新供应商、默认模型及本地模型清单。
- 保留 Codex 内置 OpenAI 登录，第三方 API Key 使用局部 `.env` 与 `env_key`。
- 配置冲突检查、备份和撤销。
- 支持深浅色、Retina、开机启动，并显示版本和 Build 号。

## 环境要求

- macOS 13 或更高版本（Apple Silicon 或 Intel）。
- 已安装并配置 Codex CLI 或桌面客户端。
- 从源码构建需要 Xcode 或 Xcode Command Line Tools。

## 下载与构建

在 [GitHub Releases](https://github.com/lesong36/codex-provider-bar/releases) 下载最新预览版。预览安装包采用 ad-hoc 签名，Developer ID 签名和 Apple 公证尚待完成，详见[发布说明](Docs/RELEASE.md)。

### DMG 安装与首次打开

1. 从 GitHub Releases 下载 `.dmg` 文件，双击打开。
2. 正常退出旧版 CodexProviderBar，将新应用拖入「应用程序」（Applications），推出磁盘镜像。
3. 在「应用程序」中打开 CodexProviderBar，查看 macOS 顶部菜单栏。

如果提示「无法验证开发者」或「Apple 无法检查其是否包含恶意软件」，请先确认安装包来自项目官方发布页，且完整性校验通过。然后尝试打开应用，进入 **系统设置 → 隐私与安全性 → 安全性 → 仍要打开**，按提示确认。此选项通常在尝试打开应用后约一小时内出现。

如遇「应用已损坏」、DMG 无法打开或安装失败，请参阅[安装故障处理](Docs/RELEASE.md#安装故障处理)。

从源码构建：

```bash
bash Build.command
```

脚本自动运行核心、HTTP 和 RPC 测试，构建 arm64/x86_64 通用二进制，并验证 `build/CodexProviderBar.app` 的本地签名。如果项目目录附加不兼容的 Finder 元数据，可将输出设置到独立的本地目录：

```bash
CODEXBAR_BUILD_DIR="$HOME/Library/Caches/CodexProviderBar/build" bash Build.command
```

构建本地测试 DMG：

```bash
bash Release.command --local
```

## 使用方法

1. 正常退出已安装的旧版工具，将新应用放入 Applications 并打开。
2. 点击菜单栏中的「管理供应商」。
3. 添加供应商，填写名称、HTTPS Base URL 和 API Key。
4. 获取模型，勾选所需模型，然后选择默认模型。
5. 保存或选择「保存并切换」。如果 Codex 桌面客户端正在运行，工具会请求你确认正常退出客户端、更新配置并重新打开。

应用默认跟随 macOS 的首选语言；首选语言中没有受支持的语言时使用英文。可在菜单栏打开「语言 / Language」，选择「跟随系统 / English / 简体中文」。选项会记住，切换立即生效，不会重启 Codex 或修改其配置。系统控件和供应商返回的消息可能保留原语言。

应用标识、偏好目录和模型清单路径保持与旧版 CodexBar 兼容，方便已有用户升级。

## 隐私与安全

- 公开仓库和安装包不包含用户真实配置、凭证或使用日志。应用没有遥测上传功能。
- 第三方 API Key 以明文形式保存在 Codex 用户目录的 `.env` 中，文件权限为 `0600`；`config.toml` 只引用变量名。请妥善保护这些本地运行文件。
- 获取模型时仅向已配置的供应商发送 Bearer Key。远程地址要求 HTTPS，并拒绝重定向和内嵌凭证的 URL。
- OpenAI 官方认证由 Codex 处理；工具不读取或修改 `auth.json` 和历史会话数据库。
- 配置快照检查在写入前检测外部修改。撤销仅恢复 `config.toml`，不回滚 API Key 和偏好。
- 自动生成的清单使用已选模型 ID 和保守的模型元数据，并保留可获得的供应商元数据。实际推理兼容性需要按供应商与 Codex 版本验证。

详见[安全说明](SECURITY.zh-CN.md)和 [Codex 兼容性](Docs/CODEX_COMPATIBILITY.md)。

## 文档

| 主题 | English | 中文 |
|---|---|---|
| 产品及工作流程 | [Product](Docs/en/PRODUCT.md) | [产品定义](Docs/PRODUCT.md) |
| 架构 | [Architecture](Docs/en/ARCHITECTURE.md) | [架构](Docs/ARCHITECTURE.md) |
| Codex 兼容性 | [Compatibility](Docs/en/CODEX_COMPATIBILITY.md) | [兼容性](Docs/CODEX_COMPATIBILITY.md) |
| 设计决策 | [Decisions](Docs/en/DECISIONS.md) | [设计决策](Docs/DECISIONS.md) |
| 开发进度 | [Status](Docs/en/STATUS.md) | [开发进度](Docs/STATUS.md) |
| 路线图 | [Roadmap](Docs/en/ROADMAP.md) | [路线图](Docs/ROADMAP.md) |
| 发布 | [Release](Docs/en/RELEASE.md) | [发布说明](Docs/RELEASE.md) |
| 安全 | [Security](SECURITY.md) | [安全说明](SECURITY.zh-CN.md) |
| 更新日志 | [Changelog](CHANGELOG.md) | [更新日志](CHANGELOG.zh-CN.md) |

## 开发与测试

- `Sources/` — Swift 原生实现。
- `Tests/` — 隔离配置、HTTP/RPC 和原生界面测试。
- `Reference/v2.0-beta4/` — 旧版功能参考，当前应用不依赖其 Python 代码。
- `Docs/` — 中文文档；`Docs/en/` 为对应英文文档。

```bash
bash Tests/GUI.command
bash Tests/GUI.command --dark --retina --menu-switch
```

目前已通过原生核心测试、异常处理、隔离 GUI、真实供应商短对话、通用二进制编译及 Rosetta x86_64 回归测试。Intel 物理机器、不同 macOS 版本、实际桌面客户端退出重开及正式公证分发仍待验收。

## 许可证

[MIT](LICENSE)。
