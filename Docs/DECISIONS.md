# Architecture decisions

[English](en/DECISIONS.md)

- 同步切换供应商、默认模型和本地模型清单，避免在错误供应商发送模型请求。
- 使用 Swift、SwiftUI 和 AppKit 的原生菜单栏应用，运行时不引入外部解释器。
- 管理界面保持三个必要输入项，自动发现模型并管理内部清单。
- 第三方凭证由 Codex 局部 `.env` 和 `env_key` 管理；内置 OpenAI 继续使用官方认证。
- 配置修改使用快照检查、互斥锁、原子替换及备份；复杂 TOML 结构拒绝编辑。
- HTTPS 模型发现仅向用户指定供应商发送 Bearer Key，不跟随重定向。
- 保留旧版配置目录和应用标识，实现从旧版 CodexBar 的兼容升级。
