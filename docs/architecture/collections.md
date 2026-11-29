# v0.4.0 收藏与清单

本机可信操作者 CLI，固定 owner local-operator，不需要外部账号或加密凭证密钥。不是生产多用户认证。匿名网页仍只查询公开允许的资料；没有私人网页写接口。真实来源收藏/清单同步未接入。

升级前备份，执行 python -m javconnect migrate。JSON 文件仅接受明确有权使用的非露骨结构化元数据，例如：

```json
{"name":"Example catalog","records":[{"source":"fixture","external_id":"DEMO-101","title":"Synthetic museum record"}]}
```

最大1 MiB、500条；拒绝未知字段、重复JSON键、冲突重复记录，完全相同身份和标题去重。选择索引基于去重后预览顺序（从0开始）。默认只预览，不初始化数据库、不写入记录。只有 --save 才写入。以下命令使用本机资料ID和清单ID（替换示例占位符）：

```sh
python -m javconnect collection-import --file example.json
python -m javconnect collection-import --file example.json --save --select 0
python -m javconnect collections
python -m javconnect collection-create --name "My catalog"
python -m javconnect collection-items --collection-id <id>
python -m javconnect library
python -m javconnect favorite --record-id <id>
python -m javconnect favorite --record-id <id> --remove
python -m javconnect record-status --record-id <id> --status completed
python -m javconnect collection-remove --collection-id <id> --record-id <id>
python -m javconnect follow --source fixture --external-id institution --label Museum
python -m javconnect follows
```

--select可重复；未指定且明确--save时保存全部。保存同名清单为追加合并，不删除旧内容；同来源ID不覆盖标题或可见性，个人笔记保留。新记录私有并建立owner关联；其他owner的私有记录或旧无owner私有记录冲突时整批回滚，不尝试自动认领。移出清单、取消收藏、取消关注不删除原资料。关注为本地标签记录，不发起网络请求。状态为planned/in_progress/completed/archived，不自动获取外部历史。CLI输出含私人资料，仅在可信终端操作。真实账号数据仍需要明确许可和独立适配。后续需实现认证、网页私人视图、同步及导出。

## 阶段复查补充

`python -m javconnect note --record-id <id>` 查看当前本机 owner 的私人笔记；`python -m javconnect note-set --record-id <id> --file note.txt --save` 明确替换（UTF-8，最多10000字符/40000字节，空文件清空）。不会更新来源标题或其他 owner 的笔记。未加入自动导出。仅授权的非露骨公开资料可用 `catalog-import --file example.json` 预览，明确 `--save --guest-visible` 新增游客资料；旧记录不改变，submitted 表示提交数量而非新增数。

## 本地清单管理及筛选

`python -m javconnect collection-rename --collection-id <id> --name "New name" --save` 重命名自己的清单，名称冲突不覆盖。`python -m javconnect collection-add --collection-id <id> --record-id <id> --save` 将可访问的已有资料加入自己的清单，重复操作不重复添加，不覆盖笔记或标题。

`python -m javconnect library --query Museum --favorite-only --status completed --limit 50 --offset 0` 可组合筛选，默认 CLI 100 条，分页限制 1–501 条。查询仅本地私人投影，游客接口不变。
