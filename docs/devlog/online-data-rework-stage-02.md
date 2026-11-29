# 在线数据重构 · 阶段二：统一在线数据层

## 基线与范围

- 核对 PR #27 已于 2026-11-29 合并，状态为 `MERGED`，合并提交 `05565baaa8e41a5c1ec3e1f9b0c587a37b9b939e`；阶段二分支从该最新 `main` 提交派生。
- 本阶段只建立供应商无关的原生在线目录契约与 Repository，不修改首页、不添加真实来源请求、不开展第三阶段。
- 本机未安装 `swift` / `xcodebuild`；PR #28 的 macOS 原生 CI 实际运行并通过 Swift Package 测试与 iOS Simulator Debug build。PR 全部 8 项 GitHub Actions 检查均已通过，验收详情见 [PR #28](https://github.com/Darkspace-As/JavArchive-Connect/pull/28)。

## 已实现

- `OnlineCatalog.swift`：能力与访问许可状态、来源描述、统一目录/评论/分类/分页模型、有限长度输入校验、分页/搜索/排行/评论请求、来源标签和请求状态；评论分页类型包含所属资料 identity。
- `CatalogProvider.swift`：异步来源无关 Provider 协议；默认实现安全失败，避免空方法产生虚假成功。
- `OnlineCatalogRepository.swift`：默认空 provider 集合、显式来源选择、能力与网络/展示权限 fail-closed 检查、详情/评论请求身份核对、返回资料来源身份核对、错误归类、取消传播、分页结果与清理 API。
- 缓存只在来源明确声明允许内存缓存时启用，遵守声明 TTL 和 LRU 数量上限；跨来源响应在缓存前拒绝。没有磁盘缓存，不读取或修改用户 SQLite、备份或私有保存资料。
- `OnlineCatalogTests.swift`：16 个本地合成 fixture 测试覆盖空来源、六种 Repository 操作的能力门控与成功路径、权限/能力拒绝、来源选择、分页/详情/评论 identity 不匹配、缓存许可/TTL/LRU、输入边界和取消行为；不会连接外部服务或混入正式首页。
- 新增[在线目录架构说明](../architecture/online-catalog.md)，README 增补阶段二能力与未接入状态。

## 风险与未完成项

- 当前没有任何已核实且授权的 provider 被注册；真实在线首页、网络传输/解析器、ViewModel 绑定及首页加载/错误/空/离线界面均尚未实现。
- JavDB 正式 API、第三方客户端许可、缓存/展示/保存许可和播放接口仍未核实；既有 `JavDBClient` 不因通用协议存在而自动获准或自动接入。
- 搜索、详情和分页未连到任何真实数据来源；fixture 结果不能代表线上可用。
- 本机 Python 基线 `pytest -q` 为 96 passed、4 skipped；原生验收以 PR #28 的 macOS CI 为准。本阶段通过的检查包括 Python 3.12/3.13、PostgreSQL、wheel、browser、Swift native、iOS Device Package 和 iOS Product Smoke Test。

## 阶段边界

阶段二 PR 完成并合入后，本次任务即在本阶段结束。阶段三由后续独立分支承接访客首页与真实不可用状态；在没有经过许可核验的数据源之前，首页不得展示假在线数据。
