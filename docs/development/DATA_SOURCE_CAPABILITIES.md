# 数据来源能力审查：JavDB

## 结论先看

截至本次检查，**没有核实到 JavDB 正式开发者 API 文档、针对独立第三方客户端的书面许可、一般性的缓存/复制/展示授权，或可供本应用合法调用的媒体播放接口**。这表示上述能力尚未验证，并不证明官方绝对没有相关安排。当前 `javdb-cli` 明确自称非官方、与 JavDB 无关联；其 MIT 许可和模拟测试不能替代 JavDB 的许可。

JavDB《使用条款》第 6 节写明，未经运营方事先书面同意，不得“promote or operate any service or content”；第 12 节称使用运营方的权利与财产需要事先书面同意，网站服务的提供也不产生默示或明示许可。这里记录的是条款原文，不构成对适用法律或用户个人浏览的法律判断。对本项目的工程决策是：**先不新增真实 JavDB 请求、抓取、缓存、远端图片、媒体访问或账号接入；先开发不绑定任何供应商的在线架构和真实不可用状态。只有在取得并核实官方书面许可及受支持接口说明后，才评估接入。**

## 能力核验表

| 项目 | 状态 | 核验结果 |
| --- | --- | --- |
| 正式授权开发者 API | **未验证** | 检查到的官方首页、About、Terms、Privacy 和 robots.txt 没有公开 API 端点、开发者文档、申请流程或第三方客户端授权声明。已检查页面未披露，不等于断言不存在。 |
| 游客可浏览范围 | **有限验证** | 可读取公开首页及 About、Terms、Privacy 等说明页；公开网页同时显示 18 岁/当地法定成年年龄确认和登录/注册入口。本次没有通过年龄确认，也未验证影片搜索、详情、排行、评论或媒体是否允许游客访问。 |
| 需要认证的功能 | **部分验证** | 官网公开登录、注册、重设密码入口；Privacy 说明注册资料涉及邮箱、用户名、出生日期及国家/地区。具体 API 的游客权限、账号等级、年龄/验证码要求未验证。 |
| 第三方客户端使用许可 | **未验证；存在明确许可门槛** | Terms §6、§12 要求涉及服务运营或站方权利/财产的使用先取得书面同意；没有找到针对本客户端的同意或 API 许可。 |
| 搜索/索引信号 | **有限验证；不是 API 接入授权** | 官方 [`robots.txt`](https://javdb.com/robots.txt) 定义 `search` 为建立搜索索引并提供搜索结果（例如链接和短摘录），并声明 `search=yes`、`ai-train=no`、`use=reference`；同一文件还列出 `Crawl-delay: 20` 及 `/search`、`/tags`、`/recent_videos` 等路径规则。该窄范围信号不能据此推定 App API、账户调用、持久缓存、封面再用或其他第三方客户端权利。未进行爬取。 |
| 缓存、展示及保存 | **未验证** | 没有找到面向第三方客户端的缓存、复制、展示或保存许可。当前 Swift 客户端不配置持久网络缓存；已有“明确点击后写入本机 SQLite”的本地保存流程，不表示远端来源已许可。 |
| 媒体/封面/播放 | **未验证** | 官网 About 提到站内流媒体等功能，并说明站内下载链接由用户分享、图片版权归原始链接所有；这些说明没有授予本客户端播放或再用权限。现有 JavDB adapter 没有媒体/磁力/播放端点。 |
| 本机私人资料 | **已验证（实现层）** | 打开线上目录不会自动写 SQLite；本地保存需要用户明确点击。在线查询状态与私人保存流程目前在不同代码路径，但尚无新通用 Repository/缓存架构。 |
| 实际连通性 | **未验证** | 项目记录显示 JavDB 自动测试使用合成 `URLProtocol` fixture，没有真实服务请求；本次也没有发出任何 JavDB API 请求。不得把夹具通过等同服务连通。 |

## 当前仓库基线

第一轮审查读取的本机 `main` 和缓存的 `origin/main` 均指向 `26d696c`（`docs: document unsigned iOS device builds`）。之后 `git fetch` 发现：实际 GitHub `main` 当时已包含 PR #24/#25；本机远端跟踪引用过期。PR #26 只提交了本报告和阶段日志，并由 GitHub 合入最新远端 `main`，没有改动或覆盖这些原生代码。

- 在被审查的 `26d696c` 快照中，[`PreviewHomeView.swift`](../../native/App/PreviewHomeView.swift) 默认进入“推荐”，显示明确标注的六条本机合成普通资料；示例榜单使用合成评分，足迹仅在页面内存。该旧快照将 JavDB 账号/目录入口放在首页。
- [`JavDBCatalogView.swift`](../../native/App/JavDBCatalogView.swift) 搜索和排行要求本机 Keychain 已有 token；详情/评论也是用户点按后加载。在线结果默认不自动保存。
- [`JavDBClient.swift`](../../native/Sources/ArchiveCore/JavDBClient.swift) 根据非官方 `javdb-cli` 参考实现登录、token 检查、搜索、详情、单页评论和排行；代码包含从 Android App 参考的请求签名与设备参数。这是候选协议适配，不是官方接口承诺或许可证明。
- [`JavDBTokenVault.swift`](../../native/Sources/ArchiveCore/JavDBTokenVault.swift) 把 token 限定保存在设备 Keychain；密码只用于登录请求。
- [`JAVDB_API_REFERENCE.md`](JAVDB_API_REFERENCE.md) 已记录该参考实现的非官方性质、模拟测试范围、缺少真实连通性与许可核验。

### 当前远端 main 的补充校验

- 当前基线为 `0ff52f9`（PR #26 合并提交）。PR [#24](https://github.com/Darkspace-As/JavArchive-Connect/pull/24) 与 [#25](https://github.com/Darkspace-As/JavArchive-Connect/pull/25) 在本任务开始前已合并：重组首页/本地/设置三栏，调整访客首页，并将 JavDB 连接入口放到设置；PR 说明均明确没有新增网络 API/认证行为。
- 现行 [`PreviewHomeView.swift`](../../native/App/PreviewHomeView.swift) 仍显示六条明确标记的合成普通资料，正式在线推荐未接入 Provider；排行榜仍以合成评分排序，热评显示“当前没有已验证的评论来源”。JavDB 连接/账号入口现在在设置中，见 [`ConnectionStatusView.swift`](../../native/App/ConnectionStatusView.swift)。
- 以上 UI 改动不改变本报告的来源许可结论，也不构成在线数据架构。后续开发从已同步的 `0ff52f9` 开始，不重复改造既有三栏导航。

## 已打开的来源

- [JavDB 使用条款](https://javdb.com/terms)：§6 包含“without the site operator's prior written consent”；§12 称使用运营方权利/财产需要事先书面同意，且服务不产生默示/明示许可。
- [JavDB robots.txt](https://javdb.com/robots.txt)：公开内容信号、爬虫路径规则及延迟要求；不包含 App API 或第三方客户端授权。
- [JavDB About](https://javdb.com/about)：介绍网站功能和年龄声明，并称下载链接由网友共享、图片版权属于原始链接。
- [JavDB Privacy](https://javdb.com/privacy?locale=en)：公开隐私说明、年龄确认及注册字段。
- [javdb-cli 项目说明](https://github.com/FlanChanXwO/javdb-cli)：项目自称 independent/unofficial，且不隶属于、不受 JavDB 背书；该第三方项目不代表上游授权。

## 测试与限制

- 当前工作区 Python 回归：`pytest -q` → **96 passed, 4 skipped**。
- 当前运行环境未安装 `swift` 或 `xcodebuild`，因此本机无法运行 Swift/XCTest、生成 iOS 模拟器 UI 或签名设备验收；需用仓库的 macOS CI 工作流验证。
- 代码审查与 fixture 测试只说明本地实现行为，不验证 JavDB 真实 API、游客权限或官方许可。

## 后续门槛

1. 先完成供应商无关的模型、Provider 能力声明、Repository、请求状态及合成 fixture 测试；fixture 不进入正式首页。
2. 正式首页、搜索、详情、排行、评论和播放器均由真实能力声明驱动。当前没有已核验的 Provider 时，显示明确的来源不可用/不支持状态，不制造网络数据。
3. 不打开登录、不使用反向工程签名连接 JavDB，不访问年龄/验证码/付费/账号限制，不抓取网页，不读取封面/播放资源。
4. 接入前需要 JavDB 运营方的书面第三方客户端/API/数据使用许可，以及对访客访问、缓存期限、展示/本机保存和媒体播放分别适用的说明。届时仍需遵守数据源自己的认证和年龄验证。
5. 若未取得许可，产品保留可用的本机资料管理功能；在线页面清楚呈现没有已验证来源，而不是把合成示例包装成在线推荐。
