# Codex 兼容性

[English](en/CODEX_COMPATIBILITY.md)

官方文档可参阅[自定义模型供应商配置](https://learn.chatgpt.com/docs/config-file/config-advanced#custom-model-providers)和包含原生 Model Providers 设置的[供应商连接指南](https://learn.chatgpt.com/docs/enterprise/connect-to-a-gateway)。
需在本地按实际版本复核文档与源码，尤其是 .env 加载、Responses API、模型清单格式、App Server 接口。

配置根目录默认 ~/.codex，兼容 CODEX_HOME 和已有目录偏好。config.toml 保存 provider 定义与当前 model_provider、model、model_catalog_json；.env 保存 env_key 对应值（明文，0600）。不操作 auth.json 或历史数据库。模型清单由程序自动生成。内置 OpenAI 恢复官方发现机制。

第三方使用 Base URL 下的 /models，Bearer Key；支持原生 models/slug 与 data/id 格式。请填写供应商提供的有效 Base URL。不要将 Key 转发到其他域名。模型 ID 不证明 Responses API 兼容性。

供应商切换需同时更新当前 model 和 model_catalog_json，避免向其他供应商发送不支持的模型 ID。实际兼容性应按当前 Codex 与供应商版本复核。

ACW（`api.aicodewith.ai`）未提供 `gpt-6.3-astra` 的推理档位时，工具会补充 `low`、`medium`、`high`、`xhigh`、`max`。保存 ACW 或从菜单栏切回 ACW 会更新已有清单；若默认模型是 Astra，则保留受支持的已选档位，否则采用模型默认档位（回退为 `medium`）。不为其他网关或模型猜测档位。

桌面版与本工具共享配置，但不能假设实时同步或现有会话自动切换。App Server 配置接口是候选优化，不是已确认的强制架构。
