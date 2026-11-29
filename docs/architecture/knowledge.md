# v0.7.0 本地知识库文件交付

仅适用于有权处理的非露骨结构化资料。本版本是本地文件集成，不是第三方 API 连接，不读取知识库中的现有内容（仅对目标同名文件做有限字节相等性检查），不访问网络或收集账号凭证。

## 操作

先选择一个已有、可信的本地输出目录。Obsidian 可选择已有 Vault 内专用文件夹，Notion 可选择普通本地导出目录。

```sh
javconnect knowledge-export --target obsidian --all-records --output ./vault/imports
javconnect knowledge-export --target obsidian --all-records --output ./vault/imports --write
javconnect knowledge-export --target notion --export-id RECORD_ID --output ./imports
javconnect knowledge-export --target notion --export-id RECORD_ID --output ./imports --write
```

默认只预览；必须明确 --write 才创建文件。可以重复 --export-id 或明确 --all-records，最多 500 条；compact/detailed 模板沿用已有导出。桌面工作台提供“知识库”入口、选中资料、目录选择、数量确认和结果提示。

## 文件行为

- Obsidian：每条资料一个 Markdown 文件，名称使用来源及外部 ID 的确定性 SHA-256 摘要，不从标题构造路径。相同文件跳过；任何已有内容变化均报告冲突，不更新或删除手写笔记。
- Notion：生成 UTF-8 BOM CSV 导入文件，文件名依据内容摘要，同一内容重复导出不会创建重复本地文件。CSV 由操作者自行在 Notion 中导入；不保证 Notion 重复导入时自动合并记录。
- 已有符号链接、特殊文件和不同内容视为冲突。在缺少 O_NOFOLLOW 的环境，已有文件保守地视为冲突。
- 写入仅创建新文件，不覆盖。批量逐文件原子发布，不是全批次事务；冲突和失败时可有其他文件已成功创建。CLI 非零退出状态表示有冲突/失败，读取输出报告后决定是否重试。
- 文件交付不输出凭证、私人笔记或清单成员关系；`detailed` 模板可包含收藏标记与状态，`compact`/`reference` 按各自字段表输出。它只交付所选资料的目录元数据，不是私人备份。完整私人备份会另行保留收藏、笔记、状态和清单，但不会包含 Provider 凭据；见[维护与备份说明](maintenance.md)。用户选择的目录必须可信，不应由不可信进程同时修改。如果目标目录已被其他软件同步，文件可能被该软件上传，需自行确认权限和隐私设置。

## 验收边界

新回归测试覆盖预览不落盘、同内容重复交付、手写文件保留、符号链接冲突、CSV 字段及缺失目录。新 CI 尚待确认；真实 Obsidian/Notion 客户端导入、Windows/iOS、Notion API、WebDAV 及远程同步未验收，不算已接入。此候选可作为后续经过授权的非露骨资料集成基础。

## v0.7.1 冲突副本

默认保留旧文件并报告冲突。仅 Obsidian 可显式追加 `--conflict-copy`（不加 `--write` 仍只预览），生成包含内容摘要的独立 Markdown 版本副本，不修改原笔记；相同副本跳过，副本被修改也报告冲突，不继续生成任意新副本。结果 `preserved_originals` 计数及 `preserved_original` 字段标示原文件；桌面可选择模板与冲突副本。v0.7.0 的 CI 失败源于 SQLite fixture 与输出目录共享，本轮修复并新增 CLI 测试，CI 待确认。未连接真实客户端或云端 API。

## v0.7.2 可复用配置

```sh
javconnect knowledge-profile --target obsidian --template reference
javconnect knowledge-profile --target obsidian --template reference --output profile.json --write
javconnect knowledge-export --profile profile.json --all-records --output ./imports
javconnect knowledge-export --profile profile.json --all-records --output ./imports --write
```

配置为严格 JSON（schema_version=1、target、template、conflict_copy），最多 4096 字节；拒绝未知/重复字段、无效版本、符号链接和无效类型；创建新文件不覆盖。配置不保存路径、资料 ID、凭证或写入权限。使用配置时不得混用 --target/--template/--conflict-copy，每次仍必须指定资料与目标目录并明确 --write。新增 reference 模板（title/source/external_id/status）不含内部 ID 和收藏标志；`detailed` 可带内部 ID、收藏和状态，但任何普通模板都不含私人笔记或清单成员关系。桌面新增 reference 模板选择，配置文件本身由 CLI 管理。v0.7.1 CI 四项通过，v0.7.2 CI 待确认。

## v0.7.3 集成策略调整

Obsidian 继续本地文件交付。Notion 的主流程改为浏览器 OAuth 登录后直接同步授权页面，旧 CSV 仅保留为兼容导出（不称为同步）。见 [Notion 同步指南](notion-sync.md)。v0.7.2 CI #186 健康测试语法错误已修复，联合候选 CI 待确认。
