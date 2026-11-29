# 供应商无关在线目录架构（阶段二）

## 当前实际状态

本阶段建立在线数据契约，但**尚未接入或注册任何在线来源**。默认构造的 `OnlineCatalogRepository()` 不包含 provider，查询会得到真实的 `noProvider` 状态；它不会回退到本地 SQLite、访客首页演示内容或测试 fixture。JavDB 候选客户端没有接入这个协议，也没有发出登录、API、抓取或媒体请求。数据源许可评估见[数据来源能力报告](../development/DATA_SOURCE_CAPABILITIES.md)。

权限状态是显式的来源声明，不是代码自动得出的授权结论。未有足够证据前必须保留 `.unverified`；不得仅因 fixture 或 mock 测试成功就声明实际服务可用。

## 分层与类型

- **Provider**：`CatalogProvider` 定义异步浏览、搜索、详情、分类、排行和评论接口。适配器提供统一类型，不把 SwiftUI 页面耦合到具体来源。协议默认实现为不支持错误；Repository 还会先检查能力声明。
- **能力与许可**：`CatalogProviderDescriptor` 分开表达 capability（访客可用、需授权、不支持、未核实）与请求、展示、私有保存、缓存许可。访问远端之前，Repository 要求能力为访客可用，并要求网络请求与资料展示许可均明确为 `.permitted`。
- **Model**：`OnlineCatalogItem`、`CatalogCategory`、`CatalogPage`、`CatalogReview`、`CatalogReviewsPage` 及 browse/search/ranking/reviews 请求为 `Sendable` 类型；输入字段、标识符、文本长度和页码范围有边界校验。评论页包含所属资料 identity。
- **Repository**：`OnlineCatalogRepository` 是 actor，负责来源选择、能力/权限门控、异步调用、取消传播、错误归类和临时分页结果。多个来源须显式选择；所有分页资料项必须属于所选 provider，详情和评论页必须与请求 identity 完全匹配，避免跨来源混入或污染缓存。
- **请求状态**：`CatalogRequestState` 表达 idle、loading、success（携带来源标签）和 failure，供后续 ViewModel 使用。结果标记为 live 或 memory cache，不把缓存伪装成实时响应。

本阶段没有获准的外部来源，因此没有虚构通用 HTTP endpoint，也没有另行实现可执行网络客户端或解析器。未来 adapter 只能按照该来源实际公开、许可的访问方式增加传输与解析逻辑，并保留取消及敏感信息脱敏约束。

## 缓存与本地资料隔离

缓存许可与网络许可分开建模。默认 `.unverified` 和 `.prohibited` 均不缓存；只有来源许可明确为 `.permittedInMemory(maxAgeSeconds:)` 才会为浏览、搜索、排行分页结果启用内存缓存。缓存按到期时间清理，以 LRU 顺序受 Repository 的 `maximumMemoryEntries` 上限约束（硬上限 500，默认 100）；非分页详情/分类/评论不会被本缓存保存。可手动调用 `clearMemoryCache()` 清理本 Repository 的临时缓存，并取得清除条目数。

缓存仅存在进程内，**不写 SQLite、用户备份或私有资料库**。阶段二未添加在线结果的保存接口。以后用户主动保存仍必须由本地资料功能明确触发，和浏览缓存分离；私有保存许可未核实前，不应把它解释为允许自动保存。

## 验证边界

`native/Tests/ArchiveCoreTests/OnlineCatalogTests.swift` 使用独立的合成 provider 和通用短标题 fixture，覆盖空来源、各 Repository 操作的能力门控与成功路径、未核实/禁止许可、来源选择、响应 identity 校验、显式缓存许可、TTL、LRU 容量、输入边界及取消传播。这些测试仅验证本地架构，不证明任何上游连通性或授权状态。生产首页仍未绑定本 Repository，现行页面状态以 README 和后续阶段记录为准。
