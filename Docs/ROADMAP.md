# 本地开发计划与验收

[English](en/ROADMAP.md)

M0：建立项目基线和版本管理。
M1：检查 macOS/Xcode/Swift/Codex 版本，执行 bash Build.command，记录实际编译与测试结果，修复错误。
M2：对照 Beta 4 验证供应商 CRUD、局部 .env、模型发现/搜索/勾选/默认模型、切换、撤销、旧偏好迁移、登录项。使用临时目录测试外部修改、缺失清单、网络失败、错误密钥、HTTP 400、重复模型、取消重启。特别检查复杂 TOML 拒绝修改、撤销仅恢复 config.toml 的限制。
M3：真机 UI 验收，深浅色、Retina、菜单栏图标、窗口布局。
M4：在获得授权的隔离配置中验证不同供应商的模型清单和新对话；测试桌面版修改后工具读取，工具修改后桌面版读取；不得修改历史会话。
M5：不同 CODEX_HOME、干净配置、已有配置、不同 Codex 版本及 Apple Silicon/Intel 测试。
M6：Developer ID、Hardened Runtime、公证、stapling、DMG；需要开发者凭证，不关闭系统保护。
M7：发布前检查名称、许可说明、秘密扫描、文档、安装升级及回滚。

当前 M0、M1 已完成，M2 核心等价和 M3 隔离 GUI 验收通过，M4 四家供应商已通过真实模型发现与推理，M5 Rosetta x86_64 回归测试通过，M6 已生成验证本地 DMG。实际桌面客户端重启、Intel 实机、公证及正式发布仍待完成。详细证据见 [开发进度](STATUS.md)。
