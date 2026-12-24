# Development status · 开发进度

[English](en/STATUS.md)

当前原生 Swift 公开预览版为 [CodexProviderBar 3.0 Alpha 6（Build 307）](https://github.com/lesong36/codex-provider-bar/releases/tag/v3.0.0-alpha.6)。项目早期称为 CodexBar，原生版兼容既有配置。Reference/v2.0-beta4 是历史 Python 版功能参考。

| 阶段 | 验证状态 |
|---|---|
| 配置核心 | CRUD、模型清单、局部环境变量、冲突检测、失败回滚、撤销及旧偏好迁移通过 |
| 模型发现 | 模拟 HTTP Bearer、400/401、密钥脱敏、重定向拒绝、分页、空列表、缓存及 RPC 通过 |
| 实机 GUI | 添加、保存、选择模型、删除、目录选择、状态栏菜单（含版本号）、登录项、深浅色与 2 倍缩放通过 |
| 真实供应商 | OpenAI 官方发现及第三方模型发现、Responses 短对话通过；私有测试配置未纳入源码 |
| 兼容性 | 两版 Codex CLI、arm64 原生测试、Rosetta x86_64 核心测试和通用二进制构建通过 |
| 分发 | 本地 DMG、镜像校验、挂载后签名与架构验证通过 |
| 正式公证 | 待 Developer ID Application 身份及公证凭证 |
| 其他兼容性 | Intel 物理机器、旧版 macOS 和实际桌面客户端退出重开待验收 |

## Reproduce · 复现验证

```bash
bash Build.command
bash Tests/GUI.command --dark --retina --menu-switch
bash Tests/GUI.command --directory
bash Release.command --local
```

自动化测试使用临时目录与示例密钥。公开仓库的代码和示例不需要有效账户凭证。实际供应商兼容性依赖供应商实现、账户和 Codex 版本；公开预览包为本地签名版本，尚未通过 Apple 公证。项目采用 MIT 许可证。
