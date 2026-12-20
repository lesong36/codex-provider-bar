# CodexBar 2.0 Beta 4 · 极简版

## 界面

名称 / API 地址 / API Key / 模型（获取、勾选） / 默认模型。无需填写模型 ID、JSON 路径或目录 URL。
供应商 ID 和环境变量名称自动管理。认证下拉菜单、高级 HTTP 设置、推理强度、WebSocket、重试、超时、Header 等不再出现在界面。现有其他配置值尽量原样保留。OpenAI 内置供应商继续由 Codex 自己登录，界面不会读取或修改认证文件。

## 开发归档

`CodexBar-beta4.zip` 保留历史应用包，不作为日常安装或运行的一部分。仅在需要回退验证时将它解压到独立目录；下方安装说明是历史记录。旧版测试可直接从归档导入 Python 模块，无需解压。

## 安装（历史说明）

退出旧版 CodexBar，将 CodexBar.app 替换到原位置。仍需 Homebrew Python 3.11+（Apple Silicon 或 Intel），当前 Beta 未签名和公证，若 macOS 拦截请通过系统设置对这个应用单独授权。原应用标识不变，登录项通常可保留；检查系统设置的登录项与扩展。

## 存储与认证

- Codex 用户配置目录通过已选目录、CODEX_HOME、默认 ~/.codex 检测。
- config.toml 保存供应商定义、env_key 引用及当前模型。新供应商生成 ID；固定协议 responses。
- API Key 只写入 $CODEX_HOME/.env（默认为 ~/.codex/.env）。文件写入权限 0600，避免写入共享变量 OPENAI_API_KEY 或 Codex 保留的 CODEX_ 前缀；为新供应商自动生成唯一变量名。API Key 以明文 dotenv 变量保存，不能分享该文件，不要将其加入 Git。
- Key 字段留空表示沿用现有 env_key。已有外部进程变量也可能继续生效，但工具不会读取 shell 配置或改变全局环境；在界面填写 Key 后写入 Codex 自己的 .env。此前使用其他认证的自定义 Provider 需重新录入 Key 才能切换为 env_key。无 API Key 的本地自定义服务并非本版新建认证模式。
- 不读取 auth.json，不传输 Key 到任何其他服务，不写入偏好、日志、程序包或 config.toml。现有用户 config.toml 的备份可能已经包含敏感字段，应保护。删除 Provider 不自动删除 .env 变量（可能与其他配置共用）。
- config.toml 和 .env 同时需要修改时，先检查快照，正常结束运行的客户端后写入；失败时尝试恢复 .env 原内容。仅更新 Key 也会正常重启客户端以重新加载变量。若共享 daemon 仍在运行，可能需要手动正常停止并重启 Codex daemon，避免影响其他会话。工具不强制杀进程、不全局设置环境变量。撤销只恢复 config.toml，API Key 不做磁盘版本备份。
- .env 采用不执行脚本的保守编辑器，只修改目标变量，保留无关行和其他变量。发现重复目标变量、多行或复杂语法会拒绝写入，避免意外覆盖。现有 API Key 不回显；只显示局部文件中是否存在对应变量。

## 模型

1. 填写供应商名称、API 地址及 API Key（已有本地 Key 可留空）。
2. 点击「获取模型…」：向 API 地址追加 /models 发出 GET 请求，使用该供应商 Bearer Key。支持常见 OpenAI data[].id 和原生 Codex models[].slug 响应。勾选需要的模型，可全选，之后从已选模型中挑选默认模型。
3. 保存或保存并切换。程序自动生成仅含勾选模型的 Codex 原生目录，并缓存本次获取的完整列表供后续勾选。目录位于 $CODEX_HOME/model-catalogs/codexbar/，不包含 API Key；内部路径不需要用户配置。切换供应商同步 model_provider、model 和 model_catalog_json。切换内置 OpenAI 清除自定义目录，恢复官方动态发现。

请填写供应商提供的有效 Base URL（例如 https://api.example.test/v1）。HTTP 400 显示请求地址及限长、隐藏 Key 的供应商 JSON 错误。刷新保留仍有效的选择；API 地址或 Key 修改后必须重新获取。获取失败显示错误，不自动替换现有清单；不跟随 HTTP 重定向；远程地址要求 HTTPS（本机回环可 HTTP）。不支持没有 /models 接口、未完整处理的分页或超过 2000 模型的清单。模型列表仅能证明服务返回该 ID，并不证明支持 Codex Responses API；实际对话需要验证。保留同供应商原有匹配模型的已知元数据，不主动猜测上下文长度或推理/视觉能力。

## 与官方客户端

两者共用用户 config.toml 和 Codex 局部 .env，配置修改后可从磁盘重新读取。CodexBar 不修改 auth.json、历史数据库、系统/项目级配置或官方客户端程序。当前菜单栏显示本地默认配置，不代表旧对话或受组织管理策略限制的实际生效值。配置锁和快照用于避免覆盖其他配置修改。目标供应商块的注释或格式可能改变，特殊 TOML 结构拒绝修改。

## 验证

test_models.py 通过模拟 HTTP 获取、Bearer Key、重定向拒绝、空清单/分页/错误处理、已选模型隔离、原生元数据及 OpenAI 恢复测试。test_core.py 通过动态供应商管理、局部变量写入/轮换、0600 权限、共用变量保护、保留其他 .env 内容、冲突处理、失败回滚、模型目录隔离及模拟 RPC 测试。Linux 环境无法验证真实 Mac 的 AppKit 窗口、桌面版及 daemon 重启、实际第三方模型请求，因此为 Beta，不是独立 Swift 或公证发布版。

官方依据：
- https://learn.chatgpt.com/docs/config-file/environment-variables
- https://learn.chatgpt.com/docs/config-file/config-advanced#custom-model-providers
- https://github.com/openai/codex/blob/main/codex-rs/arg0/src/lib.rs （load_dotenv，过滤 CODEX_ 前缀）
