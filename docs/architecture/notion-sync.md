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
