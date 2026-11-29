# v0.2.0 搜索与游客浏览

打开本机 http://127.0.0.1:8765/ 即可浏览明确允许游客查看的本机资料，不要求外部账号。先执行 migrate，按需 seed-demo，然后 serve。可选择 serve --demo-provider 开启三条固定合成资料，默认关闭。不连接真实网络来源，不搜索成人媒体，不读取私人账号、不自动保存。

## API
- GET /catalog 保持 v0.1.0 契约。
- GET /search?scope=local&q=DEMO&limit=24&offset=0 返回 records、total、limit、offset、has_more、demo_enabled。scope 可为 local、all、demo（demo 需管理员显式启动）；query 最长200字符，limit 1–100，offset 0–100000。拒绝重复或未知参数。
- GET /record?source=fixture&external_id=DEMO-001&origin=local 返回可见基础资料，非可见或不存在返回404。origin=demo 仅可访问启用的固定合成记录。saved_visible 仅表示游客可见的本地记录，不探测或暴露私人收录状态。

本地结果排序按标题及内部ID，全部模式先本地后示例；相同 source+external_id 且存在可见本地记录时本地优先，示例不重复出现（包括本地标题与示例查询匹配不同的情况）。不同来源不自动合并。分页基于当前查询结果，数据变动时不保证跨页快照。查询与详情全只读，无写入接口。默认不记录查询到应用日志或数据库；浏览器/系统其他日志不在保证范围内。UI 使用 textContent，不插入任意HTML，CSP/no-store，无外部资源。仅本机开发，不可对外部署。

SDK SearchProvider 为独立只读契约，不等于真实网络适配器。当前只有固定 DemoProvider 与本地 Store；实际外部来源、授权、主项目集成、账号及收藏功能仍待后续。未登录浏览为长期产品要求，私人数据仍需认证。

## 升级
无新迁移。旧健康测试错误绑定127.0.1.0、断言旧版本已修正；PostgreSQL重复来源插入通过RETURNING结果判断，不依赖rowcount。已有数据库如曾因旧实现产生无来源行，先备份并由管理员审查，不自动删除。SQLite定向测试通过，完整CI及真实浏览器仍待验收。
