# v0.6.0 本机文件导出

只导出本机操作者已经收录的、明确有权处理的非露骨结构化资料。无需外部登录，不访问网络、凭证、其他 owner 的私人资料或网页接口。先用 library 查看本机 ID，再选择一个或多个 --export-id，或明确 --all-records。每次最多500行。

```sh
python -m javconnect library
python -m javconnect export --export-id <id> --format md
python -m javconnect export --export-id <id> --format md --output ./catalog.md --write
python -m javconnect export --all-records --format json --template compact --output ./catalog.json --write
python -m javconnect export --all-records --format csv --output ./catalog.csv --write
python -m pip install -e '.[pdf]'
python -m javconnect export --all-records --format pdf --output ./catalog.pdf --write
```

预览仅显示数量、格式、模板及未写入状态，不创建输出文件或数据库。--write 与 --output 必须同时指定。已有目录且扩展名匹配；采用同目录私有临时文件与原子硬链接发布，已有文件及符号链接不覆盖；不支持硬链接的文件系统会报错而非退化为覆盖。目标目录应可信且私有。不要将私人文件自动同步到公共共享位置。

compact 模板包含标题、来源、来源 ID；detailed 另含本机记录 ID、收藏标记、个人状态。JSON schema_version=1，为导出格式而不是集合导入格式或完整数据库备份。Markdown 为静态标题与字段，转义标记，不生成外链或嵌入；可手工导入笔记工具。CSV 使用 UTF-8 BOM，对常见公式前缀加单引号，导入表格时仍应按文本处理。PDF 为简单分页文本；默认 Helvetica 只支持 ASCII，Unicode 需通过 --font /path/to/font.ttf 指定自行拥有合法使用权、覆盖所需字符的 TrueType 字体。尚无复杂文字排版和 iOS 实机验收。私人手写笔记不导出，不修改原始数据库，不导出账号或凭证。Obsidian/Notion/WebDAV 自动集成留待 v0.7.0。

新增回归测试覆盖 owner 隔离、模板与四格式、CSV 公式防护、Markdown 转义、禁止覆盖、预览不创建文件及 CLI 显式写入。CI 结果待确认。

第二轮复查：指定 ID 直接限定查询范围；全部导出最多读取 501 行以识别超过 500 条的请求，不再先读取整个资料库。无效的字体文件返回明确错误。仍要求中文 PDF 由用户提供合适字体，未进行 iOS 实机验收。
