# CodexProviderBar 开发约束

先阅读 README.md、Docs/ 全部文档。以 Reference/v2.0-beta4 为功能基准，以 Sources/ 为原生开发主线。不要把历史提案当成当前需求。

- Swift + SwiftUI + AppKit；正式运行不依赖 Python、Homebrew 或开发工具。
- 极简管理：只输入供应商名称、Base URL、API Key；自动获取模型，搜索、多选，从已选模型中设默认模型。清单路径、ID、环境变量名和高级参数不暴露。
- 第三方认证只使用 Codex 用户目录的 .env 与 config.toml 的 env_key；不使用钥匙串，不读取或修改 auth.json。内置 OpenAI 保留官方认证。
- 与官方桌面版共享配置；保留无关 TOML 字段，检测外部修改，失败回滚；切换同步 provider、model、catalog，恢复 OpenAI 时清除第三方清单。不修改会话数据库。
- 不泄露密钥，不提交真实配置、日志、备份或 .env；测试使用临时目录和假密钥。
- 不强杀客户端，不关闭 Gatekeeper；涉及真实配置或重启时先确认。保留可用 Beta 4 直到原生版验收。
- 不声称未执行的测试已通过。先检查 Git 状态、工具链、实际 Codex 版本与官方文档，再编译和修复；每阶段记录证据及剩余风险。
