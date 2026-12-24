# 版本演进

[English](CHANGELOG.md) | [简体中文](CHANGELOG.zh-CN.md)

- V1.0：配置切换脚本及菜单栏原型。
- V1.1：应用及状态栏图标改版。
- V2.0 Beta 1：通用管理界面（认证方案已废弃）。
- Beta 2：极简配置与 .env 认证。
- Beta 3：自动获取模型、勾选、默认模型。
- Beta 4：供应商地址兼容及 HTTP 错误详情；用户反馈功能基本正常。
- V3.0 Native Alpha 1：原生源码交付，尚未完成 macOS 编译与实机验收。
- Handoff：整理项目文档，原生及参考源码原样迁移。

- 本地接手：建立 Git 基线，修复 Swift 原始字符串定界符及构建签名问题；本机原生核心测试、Beta 4 历史测试及 Universal Binary ad-hoc 签名通过。

- V3.0 Native Alpha 2（build 302）：扩展 Beta 4 等价测试，修复配置撤销、失败备份、Key 更新、旧目录迁移、重复模型及错误脱敏；完善内置供应商和状态栏，实机验证管理、模型选择、目录切换及登录项。

- Alpha 2 发布准备：OpenAI 及三家自定义供应商真实模型查询及短对话验证通过；增加双 CLI 兼容测试证据、本地 DMG 与 Developer ID/公证构建入口。
- CodexProviderBar 3.0 Alpha 3（build 304）：正式采用新名称；保留旧版偏好路径与应用标识以兼容升级；发布前检查源码与凭证。
- CodexProviderBar 3.0 Alpha 4（build 305）：管理窗口及状态栏菜单显示应用自身的版本与 Build 号，便于核对安装版本。
- CodexProviderBar 3.0 Alpha 5（Build 306）：新增简体中文与英文界面，默认跟随系统，也可在菜单栏手动切换并记住选择。
- CodexProviderBar 3.0 Alpha 6（Build 307）：状态栏恢复显示 `ACW`；补齐 ACW 上 `gpt-6.3-astra` 的推理档位，并修正不兼容的已保存默认档位。
