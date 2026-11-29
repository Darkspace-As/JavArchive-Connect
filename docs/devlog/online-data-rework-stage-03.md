# 在线数据重构 · 阶段三：访客首页

## 基线与范围

阶段三从阶段二合并提交 `e86074693c466760c0f34f6197d0e826b0b3a432` 开始，在独立分支 `phase/03-guest-home-online-catalog` 实施。本次严格限于任务书要求的访客首页，没有进入阶段四。当前没有已核验且获准使用的在线 Provider，因此本阶段没有发起真实 JavDB 请求，也不把本地资料或测试 fixture 当作线上结果。

## 首页行为

根视图将默认无 Provider 的 `OnlineCatalogRepository` 注入 `GuestHomeView`，访客启动后通过 Repository 查询推荐资料。Repository 返回 `noProvider` 时，首页显示来源不可用状态，而不退回旧首页、合成样例或本地 SQLite。旧的 `PreviewHomeView`、示例榜单、示例搜索、示例详情、示例创作者页和未使用的示例写入方法已移除。

首页分别呈现加载、来源不可用、空结果、请求错误、设备离线和成功结果。加载与网络路径由系统 `NWPathMonitor` 管理；设备离线时不发起目录查询。空、错、离线和不可用状态提供重试，列表支持下拉刷新；搜索在没有可核验来源时提示暂不可用。若 Repository 未来返回获准的内存缓存结果，页面会将它标明为缓存来源。

本地资料库、设置与三栏导航保持独立并继续保留；访客不需要登录。UI 测试专用状态注入和网络路径覆盖只编译进 Debug 构建。

## 验证与合并

UI 回归覆盖默认无来源和无在线卡片、加载/空/错误/离线状态、重试、访客启动、本地新增资料入口及设置导航。`git diff --check` 已通过；`python3 -m pytest -q` 为 **96 passed, 4 skipped**。

[PR #29](https://github.com/Darkspace-As/JavArchive-Connect/pull/29) 的 8 项 GitHub Actions 检查全部成功：Swift 原生/CI 检查、iOS Simulator UI 冒烟、未签名 iOS 设备包构建，以及 Python 3.12/3.13、PostgreSQL、wheel 和 browser 检查。PR 已合并，`main` 合并提交为 [`6e6d65137854dacf5e607c98389bc9397648a39a`](https://github.com/Darkspace-As/JavArchive-Connect/commit/6e6d65137854dacf5e607c98389bc9397648a39a)。合并后的 [main CI](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46288194889) 也成功，合并提交的 native build、Swift Package 测试、Python、PostgreSQL、wheel 和 browser 检查全部通过。阶段三已完成；本次不开始阶段四，等待协调方推进。
