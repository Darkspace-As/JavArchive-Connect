# v0.5.0 保存与同步

升级前备份，运行 python -m javconnect migrate 至 0004_sync。现有记录默认未锁定、revision 0；新增私人变更日志。不修改收藏、清单、个人笔记或账号凭证。仅本机可信操作者，不是多用户服务器认证。

## 保存与缓存

查询默认无持久化。collection-import 默认预览，无数据库文件创建；明确 --save 后保存选中资料。已收录私人资料可在无网络时通过 library 等 CLI 读取。本机游客网页仍仅显示明确允许游客访问的资料。使用 serve --demo-provider --demo-cache 显式启用固定合成示例内存缓存（64项、60秒、LRU，访问时清理过期项，进程退出清空），不缓存本地资料、账号数据或私人结果；可见性实时查询。默认禁用；查询词会短期存在该内存缓存键中，敏感查询请勿启用。没有离线 PWA 缓存。

## 离线文件增量更新

沿用 collections.md 的授权 JSON 文件格式，仅接受非露骨结构化资料。比较已存在且仅当前 owner 持有的私有记录。公共、其他 owner、未知来源ID统一显示 unavailable；不自动认领或新增，另用明确收录流程。只支持标题变更，未出现的记录不删除。文件名、清单名不作为同步游标。

```sh
python -m javconnect sync-preview --file update.json
python -m javconnect sync-stage --file update.json --save --select 0
python -m javconnect sync-history
python -m javconnect sync-resolve --change-id <id> --decision accept --save
python -m javconnect sync-resolve --change-id <id> --decision ignore --save
python -m javconnect title-edit --record-id <id> --title "Manual title" --save
python -m javconnect title-unlock --record-id <id> --save
```

预览不写资料或日志，要求已初始化数据库；stage 仅生成待审核变更，重复相同基线/候选标题不产生重复建议；已锁定标题不生成新待审核项。resolve accept 仅在旧标题、revision、私有归属和未锁定条件仍成立时更新；否则记录 stale，不覆盖。ignore 仅记历史。手动标题编辑自动锁定，解锁会增加 revision，使旧建议失效。已忽略的同一基线与候选不会自动重开。历史最多返回100条（内部服务支持分页）。所有 CLI 输出是私人资料，避免分享。没有自动远程同步、真实数据源游标、定时任务、跨设备同步、自动字段合并或浏览器写接口。

第二轮复查新增 `sync-history --limit 100 --offset 0` 的分页 CLI（1–500条）。仍是本机历史，不包含后台自动任务。
