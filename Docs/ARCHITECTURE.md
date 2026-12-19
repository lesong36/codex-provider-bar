# 当前原生工程

[English](en/ARCHITECTURE.md)

实际交付为 swiftc 构建工程，尚无 Xcode 项目文件。不要假设存在 .xcodeproj。

| 文件 | 职责 |
|---|---|
| Sources/App.swift | SwiftUI 窗口、AppKit 状态栏、登录项、客户端重启 |
| Sources/Store.swift | 偏好迁移、配置事务、备份、清单存储 |
| Sources/ConfigDocument.swift | 保守 TOML 定向编辑 |
| Sources/LocalEnv.swift | 局部环境变量 |
| Sources/Discovery.swift | URLSession 模型发现与清单生成 |
| Sources/OfficialModels.swift | 官方模型发现 |
| Tests/CoreTests.swift | 核心测试 |
| Build.command | 测试、双架构编译、ad-hoc 签名 |

先完成现有工程编译验收，再决定是否引入 Xcode 工程或完善 TOML 解析。参考版本保留在 Reference，不作为正式运行依赖。
