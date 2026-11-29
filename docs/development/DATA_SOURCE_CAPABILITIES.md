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
| 排行数据与评论展示 | **未验证** | 现有非官方客户端参考和 fixture 不能证明第三方展示许可、游客可访问性或时间筛选能力。阶段五只实现了需来源能力声明的通用接口和真实不可用 UI；没有对 JavDB 发出请求。 |
| 浏览历史留存 | **未验证** | 没有发现允许第三方客户端保留来源条目 identity/标题的许可。通用足迹默认关闭；用户开启也不会绕过来源的独立 `browsingHistory` 许可。 |
| 合法媒体播放接口 | **未验证** | 尚未核实来源提供的授权播放 API、访问条件、年龄/订阅/DRM 要求或可用地址。阶段五只增加独立能力/许可门控及 AVKit 通用视图；没有配置 Provider 或创建媒体 URL。 |
| 本机私人资料 | **已验证（实现层）** | 打开线上目录不会自动写 SQLite；本地保存需要用户明确点击。阶段二建立通用 Repository/内存缓存契约，阶段三访客首页只通过 Repository 读取在线结果，仍与私人写入路径分离。 |
| 实际连通性 | **未验证** | 项目记录显示 JavDB 自动测试使用合成 `URLProtocol` fixture，没有真实服务请求；本次也没有发出任何 JavDB API 请求。不得把夹具通过等同服务连通。 |

## 当前仓库基线

第一轮审查读取的本机 `main` 和缓存的 `origin/main` 均指向 `26d696c`（`docs: document unsigned iOS device builds`）。之后 `git fetch` 发现：实际 GitHub `main` 当时已包含 PR #24/#25；本机远端跟踪引用过期。PR #26 只提交了本报告和阶段日志，并由 GitHub 合入最新远端 `main`，没有改动或覆盖这些原生代码。

- 在被审查的 `26d696c` 快照中，[`PreviewHomeView.swift`（历史文件）](https://github.com/Darkspace-As/JavArchive-Connect/blob/26d696c/native/App/PreviewHomeView.swift) 默认进入“推荐”，显示明确标注的六条本机合成普通资料；示例榜单使用合成评分，足迹仅在页面内存。该旧快照将 JavDB 账号/目录入口放在首页。
- [`JavDBCatalogView.swift`](../../native/App/JavDBCatalogView.swift) 搜索和排行要求本机 Keychain 已有 token；详情/评论也是用户点按后加载。在线结果默认不自动保存。
- [`JavDBClient.swift`](../../native/Sources/ArchiveCore/JavDBClient.swift) 根据非官方 `javdb-cli` 参考实现登录、token 检查、搜索、详情、单页评论和排行；代码包含从 Android App 参考的请求签名与设备参数。这是候选协议适配，不是官方接口承诺或许可证明。
- [`JavDBTokenVault.swift`](../../native/Sources/ArchiveCore/JavDBTokenVault.swift) 把 token 限定保存在设备 Keychain；密码只用于登录请求。
- [`JAVDB_API_REFERENCE.md`](JAVDB_API_REFERENCE.md) 已记录该参考实现的非官方性质、模拟测试范围、缺少真实连通性与许可核验。

### 阶段一远端 main 补充校验（历史快照）

- 阶段一补充校验时读取的基线是 `0ff52f9`（PR #26 合并提交）。PR [#24](https://github.com/Darkspace-As/JavArchive-Connect/pull/24) 与 [#25](https://github.com/Darkspace-As/JavArchive-Connect/pull/25) 已重组首页/本地/设置三栏并把 JavDB 入口移至设置；当时的说明均未新增真实网络 API 或认证行为。
- 在 `0ff52f9` 历史快照中，[`PreviewHomeView.swift`](https://github.com/Darkspace-As/JavArchive-Connect/blob/0ff52f9/native/App/PreviewHomeView.swift) 展示合成普通资料与演示评分榜，在线推荐尚未接入 Provider。此描述仅代表该历史版本，不是当前阶段三首页状态。JavDB 连接/账号入口在设置中，见 [`ConnectionStatusView.swift`](../../native/App/ConnectionStatusView.swift)。
- 阶段二 PR [#28](https://github.com/Darkspace-As/JavArchive-Connect/pull/28) 已合并到 `e86074693c466760c0f34f6197d0e826b0b3a432`；阶段三独立 PR [#29](https://github.com/Darkspace-As/JavArchive-Connect/pull/29) 已通过验证并合入 `main`，合并提交为 [`6e6d651`](https://github.com/Darkspace-As/JavArchive-Connect/commit/6e6d65137854dacf5e607c98389bc9397648a39a)。当前访客首页调用默认无 Provider 的 `OnlineCatalogRepository`，显示来源不可用，且不回退到本地或合成资料。阶段三没有发起真实 JavDB 请求。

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

## 后续门槛与执行状态

阶段一提出的供应商无关模型、Provider 能力声明、Repository、请求状态和 fixture 测试已由阶段二 PR [#28](https://github.com/Darkspace-As/JavArchive-Connect/pull/28) 完成。阶段三将访客推荐流绑定 Repository；阶段四绑定搜索/详情；阶段五增加默认关闭且受来源许可约束的本机足迹、能力门控的排行/单条评论/热评，以及只有来源同时声明播放能力和专用播放许可才会请求资源并创建 AVKit 播放器的通用路径。当前没有已核验来源或媒体播放 Provider，因此这些在线功能诚实显示不可用，且没有生成假数据或播放地址。

阶段五没有登录、真实 JavDB 请求、反向工程请求签名、网页抓取、封面或播放资源访问，也没有尝试绕过年龄、验证码、付费或账号限制。未来讨论任何真实来源仍需先核验运营方书面许可、受支持接口与该来源的访问、缓存、展示、足迹留存、评论和播放条件；用户个人操作或足迹开关并不代替来源运营方许可。若未获得适用许可，保留本地资料管理和清楚的在线来源不可用状态。
