# v0.10.3–v0.10.4 原生知识库与系统安全

面向已获准处理的普通非露骨结构化资料。独立 iOS/iPadOS 17+ 客户端，现有 Python/Web/桌面端不变。

## 本地文件

知识库页分页选择最多 25 条资料，核心渲染器每批允许 1–100 条。MD、JSON、CSV 只包含标题、来源和编号，不导出私人笔记、收藏、状态或凭证。JSON 与紧凑导入结构兼容，Markdown 对标记字符做实体编码，CSV 做引号转义和常见公式前缀保护。通过 FileExporter 明确选择本地目录；系统文件选择器的覆盖行为由系统及用户决定，不保证 CLI 的无覆盖语义。Obsidian 不登录、不自动同步。ShareLink 分享前显式生成受保护副本，用户可清除；应用异常退出后可能残留副本，需手工清理或后续增加清理机制。分享目的地收到的副本不受本应用文件保护控制。原生 PDF 尚未实现。

## Notion 官方连接

使用 Notion Developer portal 自行创建内部连接，按官方流程给所需页面授权；在原生知识库页手动录入该连接的 API 令牌。令牌保存在设备本机 Keychain，使用 WhenUnlockedThisDeviceOnly，不开启 iCloud 同步。仅保存一个连接；可明确移除本机凭证，不撤销远端授权。绝不将账号密码或 OAuth client secret 写入 IPA。参考 https://developers.notion.com/guides/authorization/overview 与 https://developers.notion.com/reference/post-search 。

查询仅使用固定 api.notion.com HTTPS、Notion-Version 2026-03-11、ephemeral session 和拒绝重定向策略。查询授权页面，选择目标页，预览所选资料数量，明确确认后创建包含标题/来源/编号的新页面。确认使用内存中的不可变资料快照；不自动更新、覆盖或删除远端页面。批次标识由目标页 UUID 和排序后的紧凑 JSON 摘要组成；本机受保护回执目录先写入 pending，成功后更新 created/page_id。回执不含明文资料或凭证。不确定结果保留占位，不自动重试，需人工核对。本地文件占位不构成跨设备幂等，也不保证系统崩溃时的完整持久性；没有图形化历史核对或回执重置。响应上限为下载后的校验，不是网络流硬限制。未连接真实账号进行测试。

## iOS 保护

应用目录、已有数据库与已存在的 SQLite sidecar 文件尝试设置 NSFileProtectionComplete；新库创建后设置该属性。受保护分享文件与回执使用 completeFileProtection。数据库仍未实现独立加密，SQLite 新 sidecar 的继承、锁屏与多窗口行为需真机验证。Keychain 仅保护令牌，不等同数据库加密；没有实现生物识别锁、完整隐私遮罩或系统级清除。首次 OAuth 浏览器登录、续期、服务端密钥交换须另行设计和部署，当前手动授权连接令牌不是用户所要求的一键账号登录。

## 验收

新增 Swift 导出与模拟 API 测试；Keychain 真实读写、设备锁屏、系统分享、Notion 实际写入、PWA 实机和签名 IPA 均未验收。前序 CI 仍有失败且日志不可取，联合 CI 待确认。
