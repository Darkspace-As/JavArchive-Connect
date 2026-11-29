# 在线数据重构 · 阶段四：搜索与详情

## 基线与范围

阶段四从最新 `main` 提交 `0dda25849454e2ed0a8bd611973a72149e383172` 开始，在独立分支 `phase/04-search-detail-binding` 实施。本阶段严格对应任务书：“完成通用搜索、分页、筛选和详情页面的数据绑定。保证在线浏览与本地保存相互独立。”本次没有开始阶段五。

当前没有已核验且获准使用的在线 Provider，因此没有调用 JavDB 或其他外部服务，不以本地私人资料、示例或测试 fixture 充当在线结果。

## 搜索、筛选和分页

首页搜索入口进入通用 `OnlineCatalogSearchView`，由 `OnlineCatalogRepository` 读取来源清单、分类和在线搜索结果。查询统一承载关键词或编号；请求绑定页码、页大小及可选分类筛选。若配置了多个来源，界面要求显式选择；搜索与分类请求沿用同一来源。没有来源或许可未核实/不允许时显示来源不可用状态，不触达 Provider。

页面区分加载、空结果、来源不可用和请求错误状态，支持重试、加载下一页及失败后重试。首屏和跨页都按 `CatalogItemIdentity` 去重，Repository 也会在缓存前验证响应页码，避免错页污染缓存或触发不稳定的 SwiftUI identity。搜索历史仅存本机 `UserDefaults`，可关闭或清除，不作为搜索字段发送。

## 详情与私人保存

搜索结果进入通用 `OnlineCatalogDetailView`，通过 `CatalogItemIdentity` 绑定详情查询，并展示通用模型当前提供的资料字段。详情请求、重试、下拉刷新和离页均有取消与 generation 防护。

在线数据到私人引用的映射 `OnlineCatalogLocalReference` 是纯值转换，不会写库。只有详情查询成功、来源明确允许私人保存且用户主动按下“保存到本机私人资料”后，才会调用独立的 `WorkspaceModel`/SQLite 保存路径；无许可或未核实状态不开放保存。重复条目不覆盖本地既有记录。在线搜索和浏览不会查询本地私人资料，也不会自动持久化在线结果。

## 真实来源与字段边界

默认 Repository 仍无 Provider，故搜索和详情均显示诚实不可用状态。分类、分页、来源选择和详情绑定现在由通用 Repository 驱动；这不等于真实数据源已经接入。详情仅能展示 `OnlineCatalogItem` 现有字段，不包含来源专属页面、真人档案、评论、图片或媒体播放功能；扩展字段须另行审查来源能力、许可和阶段范围。

## 验证状态

阶段四改动已通过 `git diff --check`；本轮已有 Python 回归结果为 **96 passed, 4 skipped**。当前沙箱没有 Swift/Xcode 工具链，原生 Swift Package、iOS 模拟器构建及 UI 测试须由 PR 的 macOS GitHub Actions 验证。PR 和 CI 最终结果将在本日志后续验收记录中补齐；在通过前不宣称原生构建完成。

## PR 与 CI 验收记录

阶段四以 PR [#31](https://github.com/Darkspace-As/JavArchive-Connect/pull/31) 提交，8 项 PR 状态检查现已全部成功。CI run [46291804294](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46291804294) 的 6 个 job 通过，涵盖 Swift Package 与 iOS 模拟器构建、Python 3.12/3.13、PostgreSQL、wheel 和 browser；独立的 [iOS UI 冒烟 run 46291804436](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46291804436) 与[未签名 ARM64 设备包 run 46291804352](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46291804352)也通过。设备构建 artifact 保留至 2026-12-06。

首次 browser run 的 WebKit 测试在访问关于页时未能于 5 秒内完成 `/health` 状态请求，界面仍显示“正在读取版本…”。检查确认该测试、页面和健康接口不在阶段四变更范围内；只重跑失败 job 后通过，因此没有为该次暂态超时修改产品代码或测试。

本阶段没有接入未经核验的数据源、没有开始阶段五，也没有发布新版本。PR 检查结果与合并后 `main` CI 是两项独立验证；`main` CI 应以合并后的 workflow 最新运行记录为准。
