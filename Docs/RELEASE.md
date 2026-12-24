# 原生版发布说明

[English](en/RELEASE.md)

## 版本管理

应用版本和构建号以 `Resources/Info.plist` 为准。本预览系列的 `CFBundleShortVersionString` 保持 `3.0`，每次发布递增 `CFBundleVersion`、更新中英文更新日志，并将实际构建的源码提交标记为 `v3.0.0-alpha.N`。DMG 与 SHA-256 清单一同发布，不复用已发布的标签或构建号。

## 本地测试 DMG

```bash
bash Release.command --local
```

脚本在临时目录构建 Universal App，运行原生核心与网络测试，将应用和 Applications 链接打包为只读压缩 DMG，验证镜像、应用签名和二进制架构。结果位于 `build/`，可通过 `CODEXBAR_RELEASE_DIR` 设置输出目录。已存在的同名产物会阻止覆盖。此模式采用本地 ad-hoc 应用签名，用于内部验证。

当前公开预览版为 [3.0 Alpha 6（Build 307）](https://github.com/lesong36/codex-provider-bar/releases/tag/v3.0.0-alpha.6)，对应安装包 `CodexProviderBar-3.0-307-local.dmg` 已完成完整性校验、挂载、应用签名及双架构验证。最低部署目标为 macOS 13，Apple Silicon 上已测试 arm64 与 Rosetta x86_64 两套核心程序。

## 安装故障处理

预览版采用 ad-hoc 签名，尚未通过 Apple 公证。请仅从 [GitHub Releases](https://github.com/lesong36/codex-provider-bar/releases) 下载并校验安装包。

### DMG 无法打开或校验失败

下载同一发布页的 DMG 和 SHA-256 校验文件。假设两个文件均位于「下载」目录，以 Build 307 为例，在终端运行：

```bash
cd ~/Downloads
shasum -a 256 -c CodexProviderBar-3.0-307-SHA256SUMS.txt
hdiutil verify CodexProviderBar-3.0-307-local.dmg
```

如下载其他 Build，请使用对应文件名。若哈希不匹配或镜像校验失败，请重新下载安装包。校验通过后，双击 DMG，将 CodexProviderBar 拖入「应用程序」，再推出镜像。若无法替换旧版，请先从菜单栏正常退出旧版，并检查目标文件夹的写入权限及磁盘剩余空间。

### 无法验证开发者或 Apple 无法检查恶意软件

确认下载来源及文件完整性后，尝试从「应用程序」打开 CodexProviderBar。进入「系统设置 → 隐私与安全性」，在「安全性」区域点击「仍要打开」，按提示确认并授权。按钮通常在尝试打开后约一小时内可用。企业管理设备可能限制该操作。

该操作为本应用创建单独的安全例外。系统安全防护应保持启用。参考 [Apple 安全打开 Mac 应用指南](https://support.apple.com/zh-cn/102445)。

### 提示应用已损坏或无法打开

首先重新下载并核对 SHA-256，安装后在终端验证应用签名完整性：

```bash
codesign --verify --strict --verbose=2 /Applications/CodexProviderBar.app
```

如果签名验证失败，或 macOS 明确报告应用含有恶意软件、会损坏电脑，请停止打开该应用。若重新下载且校验通过后仍无法启动，可从源码使用 `bash Build.command` 构建本地版本，或在 GitHub Issues 提交错误提示、macOS 版本及应用版本。

### 打开后未出现窗口

CodexProviderBar 是菜单栏应用。请检查屏幕顶部的菜单栏图标，必要时关闭仍在运行的旧版后重新打开。最低系统要求为 macOS 13，安装包同时支持 Apple Silicon 与 Intel。

## Developer ID 分发

正式包需要有效的 Developer ID Application 签名身份及已经配置的 `notarytool` 公证凭证 profile。确认正式名称、版本和授权后执行：

```bash
CODEXBAR_DEVELOPER_ID='Developer ID Application: YOUR NAME (TEAMID)' \
CODEXBAR_NOTARY_PROFILE='your-notary-profile' \
bash Release.command --notarize
```

脚本在新构建的应用上启用 Hardened Runtime 与安全时间戳，验证签名，生成并签名 DMG，提交 Apple 公证服务。接受后 stapling、验证及 Gatekeeper 评估通过才生成带 `notarized` 后缀的最终文件。当前机器缺少所需签名身份，正式路径尚未实测。公证凭证由开发者在系统中配置，项目不保存凭证。

参考 Apple 官方文档：[Mac 软件打包](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution)、[公证 macOS 软件](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)。

## 发布前剩余事项

- 应用采用 CodexProviderBar 名称，兼容旧版配置。
- 项目采用 MIT 许可证；正式版发布信息和版本在发布前确认。
- 实际 Codex 桌面端退出重开及配置切换验收、Intel 物理机器与旧版 macOS 验证。
- Developer ID 签名、公证、干净机器通过 Gatekeeper 后安装、升级及回滚验收。
- 公开发布由确认后的正式版本及分发安排决定。
