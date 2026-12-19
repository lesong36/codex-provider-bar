# 安全说明

[English](SECURITY.md) | [简体中文](SECURITY.zh-CN.md)

如果发现可能的安全漏洞，请在支持的情况下使用仓库的私密安全报告功能。不要在公开 Issue 或 Pull Request 中提交真实 API Key、访问令牌、`auth.json`、`.env` 文件、个人 `config.toml` 内容、私有接口地址或会话日志。

API Key 保存在 Codex 本地 `.env` 文件中，仅允许所有者访问。CodexProviderBar 获取模型时只将 Key 发送至已配置的供应商模型发现接口；实际推理时由 Codex 使用配置的凭证。远程模型发现要求 HTTPS，并拒绝 HTTP 重定向。内置 OpenAI 认证由 Codex 自身管理。

公开测试使用模拟凭证和保留测试域名。运行时状态及构建产物均排除在 Git 版本控制之外。
