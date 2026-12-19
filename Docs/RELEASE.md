# 原生版发布说明

[English](en/RELEASE.md)

## 本地测试 DMG

```bash
bash Release.command --local
```

脚本在临时目录构建 Universal App，运行原生核心与网络测试，将应用和 Applications 链接打包为只读压缩 DMG，验证镜像、应用签名和二进制架构。结果位于 `build/`，可通过 `CODEXBAR_RELEASE_DIR` 设置输出目录。已存在的同名产物会阻止覆盖。此模式采用本地 ad-hoc 应用签名，用于内部验证。

当前预览测试包 `CodexProviderBar-3.0-305-local.dmg` 已完成完整性校验及挂载验证。最低部署目标为 macOS 13，Apple Silicon 上已测试 arm64 与 Rosetta x86_64 两套核心程序。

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
