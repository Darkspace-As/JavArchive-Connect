# 供应商无关在线目录架构（阶段二—五）

## 当前实际状态

阶段二建立了通用在线数据契约；阶段三将访客首页推荐流绑定到 `OnlineCatalogRepository`；阶段四增加搜索和详情；阶段五增加足迹、排行榜、热评、单条评论及合法播放的通用模块。默认 `OnlineCatalogRepository()` 不含 Provider，因此线上栏目如实显示来源不可用，不回退到私人 SQLite、演示数据或测试 fixture。JavDB 候选客户端没有接入此协议，本项目没有对 JavDB 或其他外部服务发起请求。来源许可情况见[数据来源能力报告](../development/DATA_SOURCE_CAPABILITIES.md)。

权限状态是显式的来源声明，不是代码自动得出的授权结论。未有证据前必须保留 `.unverified`；不得仅因 fixture 或 mock 测试成功就声明真实服务可用。

## 分层与类型

- **Provider**：`CatalogProvider` 定义异步浏览、搜索、详情、分类、排行、单条评论、热评及播放资源接口。适配器只提供自己真实实现的操作，协议默认方法均失败关闭。
- **能力与许可**：`CatalogProviderDescriptor` 分开表达访客可用、需授权、不支持或未核实的能力，以及网络请求、资料展示、私人保存、缓存、浏览足迹保留和媒体播放许可。Repository 在触达 Provider 前检查能力和相关许可。
- **模型**：`OnlineCatalogItem`、`CatalogCategory`、分页类型、`CatalogReview`、`CatalogHotReview`、请求类型和 `CatalogPlaybackAsset` 均有边界校验。热评页按复合 identity 稳定去重；播放资源只接受 HTTPS、包含主机且不含 user/password 或 fragment 的地址。
- **Repository**：`OnlineCatalogRepository` 是 actor，负责来源选择、能力/权限门控、异步调用、取消传播、错误归类和获准的临时分页缓存。多个来源必须明确选择；详情、评论和播放资源须匹配请求 identity；分页资料项须属于所选来源，避免跨来源混入。
- **结果状态**：`CatalogRequestState` 表达 idle、loading、success（带 live/cache 来源标签）和 failure。结果不把获准缓存伪装成实时响应。

## 阶段五页面与边界

首页二级导航包含足迹、推荐、排行榜和热评；默认仍为推荐，可点按切换或横向滑动。榜单采用左侧分类、右侧内容布局，提供日、周、月、季度、年度和全部周期；热评提供周度、月度、季度、年度和全部筛选。只有来源显式声明相应能力且网络/展示权限获准，Repository 才会调用 Provider。详情页评论也走同一评论 capability。来源返回空结果时显示真实空状态，不生成评分、排行或评论。未选中的榜单/热评页面不会发起请求，多来源时要求明确选源。

足迹由 `CatalogBrowsingHistoryStore` 独立管理，与在线缓存和私人 SQLite 分离。用户显式开启后才会记录，默认关闭；关闭会停止新增但保留现存记录，用户可清除全部。存储只记录最近访问 identity、标题和时间，最多 500 条，写入独立 Application Support JSON 文件，启用 iOS 文件保护并排除设备备份。即便用户开启开关，只有来源另外声明 `browsingHistory == .permitted` 且允许展示时才会写入；用户选择和来源许可互不替代。

详情页只在 Provider 描述中同时确认访客媒体播放能力、网络请求、展示及专用 `mediaPlayback` 许可后显示播放按钮。按下按钮后 Repository 再次执行门控、请求来源返回的播放资源并核对 identity；只有得到合格的 HTTPS 资源后才构造 AVKit 播放器。没有合规来源时显示不可用提示，不请求媒体 URL、不创建播放器，也不绕过登录、年龄验证、订阅或 DRM。AVKit 原生控制提供播放、暂停、进度与全屏能力；真实媒体、网络中断和账号限制尚未验收。

## 在线数据与私人资料隔离

在线浏览、搜索、详情、评论、排行、播放器和获准的内存缓存均与私人 SQLite 分离。`OnlineCatalogLocalReference` 只做字段映射，不执行写入。只有详情 Provider 明确声明 `privateSave == .permitted` 且用户主动点击“保存到本机私人资料”后，才会写入本机库；重复条目不会覆盖原资料。足迹是单独受控的本机浏览状态，不会写入私人库或用户备份。

缓存许可与网络许可分开建模。默认 `.unverified` 和 `.prohibited` 均不缓存；只有来源许可明确为 `.permittedInMemory(maxAgeSeconds:)` 才会为浏览、搜索、排行分页结果启用内存缓存。缓存按 TTL 清理，并受 Repository 的 LRU 容量上限约束；详情、分类、评论与播放资源不会被分页缓存保存。`clearMemoryCache()` 只清除 Repository 临时缓存。

## 验证边界

`native/Tests/ArchiveCoreTests/OnlineCatalogTests.swift` 使用隔离的合成 Provider，覆盖能力失败关闭、跨来源 identity 检查、热评与播放权限门控、HTTPS 播放资源约束、历史留存许可以及显式缓存许可。这些测试只验证本地架构，不证明任何上游连通性或授权状态。`CatalogBrowsingHistoryTests.swift` 覆盖足迹默认关闭、时间排序、重复访问更新、关闭后停止新增、清除及 SQLite 隔离。iOS UI 冒烟测试覆盖无来源时的榜单/热评不可用状态和足迹默认状态。真实数据来源、用户授权、AVKit 真机播放和签名设备验收仍未完成。
