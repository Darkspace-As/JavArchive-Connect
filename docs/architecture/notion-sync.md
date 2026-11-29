# Notion 官方 OAuth 同步（v0.7.3 候选）

## 方式
Obsidian 保留本地文件导出；Notion 主入口通过 OAuth 授权后直接写入所选 Notion 父页面。旧 CSV 仅为兼容导出，不是同步。只处理授权非露骨结构化资料。

## 开发者配置与本机测试
在 https://www.notion.so/my-integrations 注册自己的 OAuth integration，启用读取和插入内容权限，配置回调 http://localhost:8766/notion/callback。该回调是否被实际配置接受尚未实测；若不被允许，需要另行实现注册的 HTTPS 服务端回调，不能绕过官方要求。Client ID 和 Secret 通过 JAVCONNECT_NOTION_CLIENT_ID、JAVCONNECT_NOTION_CLIENT_SECRET 环境变量提供，禁止硬编码或提交仓库。当前为可信本机操作者方案，发布给其他用户前应将 OAuth 客户端密钥和交换流程移到可信后端，不在公开客户端分发。

设置 JAVCONNECT_VAULT_KEY_FILE 为绝对私有密钥路径，首次执行 account-key-init，运行 migrate 后：

```sh
javconnect notion-login --save
javconnect accounts
javconnect notion-sync --parent-page UUID --all-records
javconnect notion-sync --parent-page UUID --all-records --account-id LOCAL_ID --write
```

登录通过浏览器官方授权页面，回调校验一次性随机 state；令牌对存入现有 AES-GCM vault，不输出明文。30 天为本地授权使用窗口，并非 Notion 令牌寿命；实际失效、到期后需重新授权，本版未实现刷新或远程撤销。account-disconnect 仅清除本地授权，远程撤销使用 Notion 官方设置。

同步预览不联网，不需要账号，每次明确选择资料和授权父页面，--write 才读取指定父页面子项并创建新页面。一批 1–50 条，默认 reference 模板，生成确定性摘要标题；同名子页只返回 existing，不声称核验内容，不修改已有页面。并发或不确定网络结果仍可能产生重复；不要盲目重试，应先查看目标页面。不是双向同步，不自动更新或删除，不输出私人笔记、密码、Cookie。桌面入口拆分为 Obsidian 与 Notion。桌面同步操作暂时是阻塞式，尚未做图形实测。

API 版本固定 2026-03-11。参考官方文档：
- https://developers.notion.com/guides/authorization/overview
- https://developers.notion.com/reference/create-a-token
- https://developers.notion.com/reference/post-page

## 验收
测试只使用合成令牌和模拟 API，真实 Notion 开发者配置、登录、写入、刷新及移动端验收未完成。不得把模拟测试当作真实连接成功。CI 待确认。

## v0.7.4 授权续期及安全核对

```sh
javconnect notion-refresh --account-id LOCAL_ID --save
javconnect notion-pages --account-id LOCAL_ID --query Notes
javconnect notion-check --account-id LOCAL_ID --parent-page UUID --all-records
```

续期使用官方 POST /v1/oauth/token refresh_token 流程，显式保存新令牌对，数据库事务中锁定所属账号并校验 bot/workspace 身份。本地 30 天窗口过期须重新授权；远端续期成功但本机存储失败时也可能需要重新授权。授权页面搜索使用官方 POST /v1/search，每页 50 条、只返回标题和 ID；结果受 Notion 授权范围及搜索限制影响，不代表完整工作区。桌面端已加入页面选择。notion-check 仅读取远程子页面，使用与原批次相同的选中资料、模板、父页面；同名仅表示存在，不证明内容一致。未找到不保证先前请求未写入，不自动重试。仍未实现持久化条目级映射、并发幂等、自动续期及后台同步。参考：https://developers.notion.com/reference/refresh-a-token 和 https://developers.notion.com/reference/post-search 。真实账号、客户端和设备尚未验证，新 CI 待确认。

## v0.7.5 持久化同步记录

升级前备份，再执行 javconnect migrate（新增 0005_notion_ledger，两张表，不改写已有表）。

```sh
javconnect notion-history
javconnect notion-delivery --delivery-id ID
javconnect notion-reconcile --delivery-id ID --save
```

同步前原子占位，同一账号、父页、资料 ID 集合与规范化负载摘要重复时返回已有记录；pending/uncertain 不重发，created/existing 仅代表历史回执，不保证远端仍存在。记录只保存 ID、摘要、模板、状态和时间，不存明文令牌或资料正文。notion-reconcile 以原选中资料重建负载，摘要不一致时拒绝核对并提示人工检查；只执行远端读取，发现同名批次时记录 existing，不验证正文。not_found 不解除不确定状态；本版不提供盲目重发或删除回执。CLI 与桌面采用台账。关联为本地资料到批次页面，不是 Notion 独立条目或 block ID 映射，也不是跨设备幂等。数据库升级后旧版本备份须在独立位置迁移才能按当前结构校验。真实 OAuth/API、客户端与设备尚未实测；CI 待确认。
