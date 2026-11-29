# 供应商无关在线目录架构（阶段二—四）

## 当前实际状态

阶段二建立了通用在线数据契约；阶段三将访客首页绑定到 `OnlineCatalogRepository`；阶段四增加了通用搜索与详情页面绑定。当前默认构造的 `OnlineCatalogRepository()` 仍不包含 provider，因此首页、搜索和详情会诚实呈现无已核验来源状态，不会回退到本机 SQLite、演示数据或测试 fixture。JavDB 候选客户端没有接入此协议；本阶段没有对 JavDB 或其他外部服务发出请求。数据源许可评估见[数据来源能力报告](../development/DATA_SOURCE_CAPABILITIES.md)。

权限状态是显式的来源声明，不是代码自动得出的授权结论。未有足够证据前必须保留 `.unverified`；不得仅因 fixture 或 mock 测试成功就声明实际服务可用。

## 分层与类型

- **Provider**：`CatalogProvider` 定义异步浏览、搜索、详情、分类、排行和评论接口。适配器提供统一类型，不把 SwiftUI 页面耦合到具体来源。协议默认实现为不支持错误；Repository 还会先检查能力声明。
- **能力与许可**：`CatalogProviderDescriptor` 分开表达 capability（访客可用、需授权、不支持、未核实）与请求、展示、私有保存、缓存许可。访问远端之前，Repository 要求能力为访客可用，并要求网络请求与资料展示许可均明确为 `.permitted`。
- **Model**：`OnlineCatalogItem`、`CatalogCategory`、`CatalogPage`、`CatalogReview`、`CatalogReviewsPage` 及 browse/search/ranking/reviews 请求为 `Sendable` 类型；输入字段、标识符、文本长度和页码范围有边界校验。分页页内按 `CatalogItemIdentity` 稳定去重，保留同一 identity 的首次出现。
- **Repository**：`OnlineCatalogRepository` 是 actor，负责来源选择、能力/权限门控、异步调用、取消传播、错误归类和临时分页结果，并在缓存前核对响应页码。多个来源须显式选择；所有分页资料项必须属于所选 provider，详情和评论页必须与请求 identity 完全匹配，避免跨来源混入或污染缓存。
- **请求状态**：`CatalogRequestState` 表达 idle、loading、success（携带来源标签）和 failure，供 ViewModel 使用。结果标记为 live 或 memory cache，不把缓存伪装成实时响应。

## SwiftUI 数据绑定（阶段四）

`OnlineCatalogSearchView` 通过 Repository 请求关键词/编号搜索，传递页码、每页数量和可选分类。分类列表来自所选 provider；当存在多个来源时，界面要求用户明确选一个来源；未选择时 Repository 会拒绝搜索，不触达 Provider。结果支持分页追加、跨页 identity 去重、重试、加载中、空结果、来源不可用和请求错误状态。搜索历史仅保存在本机 `UserDefaults`，可以关闭或清除，不会作为在线搜索字段上传。

`OnlineCatalogDetailView` 以 `CatalogItemIdentity` 请求详情，展示通用模型当前承载的标题、编号、日期、时长、评分、制作方、系列、分类、关联人员和简介字段。页面重试、下拉刷新和离页操作会取消失效请求；详情是否加载与是否允许私人保存分别判定。

在线浏览、搜索结果、详情和获准的内存缓存均与私人 SQLite 分离。`OnlineCatalogLocalReference` 只做字段映射，不执行写入。只有详情请求成功、provider 明确声明 `privateSave == .permitted`，且用户主动点按详情页的“保存到本机私人资料”按钮时，才会尝试写入本机数据库；重复条目不会覆盖原资料。权限未核实或被禁止时，保存操作不可用。

本阶段没有获准的外部来源，因此没有虚构通用 HTTP endpoint，也没有另行实现可执行网络客户端或解析器。未来 adapter 只能按照该来源实际公开、许可的访问方式增加传输与解析逻辑，并保留取消及敏感信息脱敏约束。

## 缓存与本地资料隔离

缓存许可与网络许可分开建模。默认 `.unverified` 和 `.prohibited` 均不缓存；只有来源许可明确为 `.permittedInMemory(maxAgeSeconds:)` 才会为浏览、搜索、排行分页结果启用内存缓存。缓存按到期时间清理，以 LRU 顺序受 Repository 的 `maximumMemoryEntries` 上限约束（硬上限 500，默认 100）；非分页详情/分类/评论不会被本缓存保存。可手动调用 `clearMemoryCache()` 清理本 Repository 的临时缓存，并取得清除条目数。

缓存仅存在进程内，**不写 SQLite、用户备份或私有资料库**。阶段四没有引入浏览即保存或自动同步；只有上述明确许可和用户主动操作才能新增本地引用。

## 验证边界

`native/Tests/ArchiveCoreTests/OnlineCatalogTests.swift` 使用独立的合成 provider 和通用短标题 fixture，覆盖空来源、各 Repository 操作的能力门控与成功路径、未核实/禁止许可、来源选择、响应 identity 校验、显式缓存许可、TTL、LRU 容量、分页 identity 去重、输入边界及取消传播。这些测试仅验证本地架构，不证明任何上游连通性或授权状态。首页、通用搜索和详情页均绑定 Repository；没有真实 provider 时，所有页面如实显示来源不可用，不会展示合成结果或读取私人资料填充在线列表。
