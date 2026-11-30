<div align="center">

<img src="docs/images/banner.svg" alt="JavArchive Connect — Independent · Local-first · Privacy-first" width="100%">

[![Release](https://img.shields.io/github/v/release/Darkspace-As/JavArchive-Connect?include_prereleases&label=Release&color=9b4662)](https://github.com/Darkspace-As/JavArchive-Connect/releases)
[![CI](https://github.com/Darkspace-As/JavArchive-Connect/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Darkspace-As/JavArchive-Connect/actions/workflows/ci.yml)
![iOS](https://img.shields.io/badge/iOS%20%2F%20iPadOS-17%2B-555555)
![SwiftUI](https://img.shields.io/badge/SwiftUI-native-F05138)
![Python](https://img.shields.io/badge/Python-3.12%2B-3776AB)
![Storage](https://img.shields.io/badge/Storage-SQLite%20%2F%20PostgreSQL-64748b)

**独立资料管理 · 私人归档 · 知识库交付**

[项目介绍](#项目介绍) · [下载与版本](#下载与版本) · [原生界面](#原生界面) · [功能](#功能一览) · [快速开始](#快速开始) · [技术文档](#技术文档)

</div>

## 项目介绍

JavArchive Connect（应用名称 **JavConnect**）是独立运行的资料归档与个人知识管理工程，最初作为 [JavArchive](https://github.com/Darkspace-As/JavArchive) 的独立扩展项目设计。它包含 iPhone/iPad 原生应用、Python SDK、CLI、本机 Web 工作台和桌面工具，通过明确选择的文件交换资料。

项目采用本地优先设计：私人数据默认保存在本机；iOS 在线目录不以本地或合成示例冒充远端结果；导入、保存及对外写入须由用户明确选择。Python 本机工作台的 `seed-demo` 是独立的可选演示数据，不是在线来源。

> **阶段四至七已合入 main（截至 2026-11-30）：** PR [#31](https://github.com/Darkspace-As/JavArchive-Connect/pull/31) 完成通用在线搜索、筛选、分页和详情绑定；PR [#32](https://github.com/Darkspace-As/JavArchive-Connect/pull/32) 增加按来源能力门控的足迹、排行、热评及播放器；PR [#33](https://github.com/Darkspace-As/JavArchive-Connect/pull/33) 与 [#34](https://github.com/Darkspace-As/JavArchive-Connect/pull/34) 完成账号边界和文档；PR [#35](https://github.com/Darkspace-As/JavArchive-Connect/pull/35) 完成自动化测试阶段。Stage 7 PR 检查通过，合并后的 [main CI run 46311928546](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46311928546) 成功；此前本地 Python 回归为 97 passed、4 skipped。用户选择跳过签名真机验收，因此真机安装与运行仍待测，不能视为已通过。

> **阶段八版本候选：** [PR #36](https://github.com/Darkspace-As/JavArchive-Connect/pull/36) 准备 `0.21.0`，iOS build 为 `10`。本次版本统一后的本地 `python3 -m pytest -q` 为 97 passed、4 skipped；这是本地回归，不代替 PR/main CI。Preview 发行会在 main CI、未签名 ARM64 IPA 与 Python wheel 均核验后，按具体载荷人工审核发布；现有自动发行工作流只针对已存在的历史 `v0.13.0`，不会自动创建 `v0.21.0`。当前没有已核验/获准的实时数据来源；本轮不访问 JavDB。

## 下载与版本

| 获取渠道 | 当前版本 / 内容 | 状态 |
| --- | --- | --- |
| [GitHub Releases](https://github.com/Darkspace-As/JavArchive-Connect/releases) | 已创建的预发行版和历史版本 | 当前公开版本、正文与附件以发布页实际内容为准 |
| [iOS Device Package 工作流](https://github.com/Darkspace-As/JavArchive-Connect/actions/workflows/ios-device.yml) | main 上手动生成的未签名 ARM64 IPA | 临时 Actions artifact，通常保留 7 天 |
| [main 源码](https://github.com/Darkspace-As/JavArchive-Connect/tree/main) | 已合入 main 的当前源码 | 仅代表已合并代码 |
| [Stage 8 PR #36](https://github.com/Darkspace-As/JavArchive-Connect/pull/36) | v0.21.0 Preview 版本候选 | PR 页面显示验收与合并状态；是否公开发行以 Releases 页面为准 |
| [构建与安装文档](docs/architecture/ios-installation.md) | iOS 17+ / iPadOS 17+，合法签名环境 | 设备验收待完成 |

Actions 附件不是 Release 文件。GitHub 移动客户端可能不显示 Artifacts，需在浏览器登录 GitHub 后打开运行记录。构建附件通常是 ZIP 容器，按安装文档查看构建信息和校验值；附件过期后需重新构建。项目只生成未签名设备包，不提供已签名的安装包，尚未上架 App Store 或 TestFlight。

## 原生界面

> 首页已采用访客在线资料流与真实状态界面；没有已核验来源时不展示演示内容。下方示意图只表达三栏导航结构，不是现行首页截图。

<div align="center">
<img src="docs/images/native-navigation.svg" width="100%" alt="首页、本地、设置的三栏界面布局示意">
</div>

*上图为依据当前 SwiftUI 导航结构绘制的原创界面示意，不是真机截图，不代表已经完成远端数据接入或像素级还原。*

### 首页

首页默认进入访客浏览，并通过 `OnlineCatalogRepository` 请求推荐资料。当前默认 Repository 没有已核验的 Provider，因此显示明确的来源不可用状态，不会把本地资料、测试夹具或合成示例伪装成在线结果。账号连接不占首屏，入口仍在设置中。

| 页面 | 当前内容 |
| --- | --- |
| 加载 | 正在检查可用的数据来源 |
| 无可用来源 | 明确说明尚无已核验且允许访客浏览的来源，不回退到本地资料 |
| 无数据 / 请求错误 | 分别展示空结果和错误，可手动重试 |
| 离线 | 检查设备网络状态并提示恢复连接后重试；私人资料仍由本地栏目访问 |
| 搜索 | 通用搜索页通过 Repository 查询关键词/编号，支持来源选择、分类筛选、分页和详情导航；没有可核验来源时显示不可用，不运行示例搜索 |
| 足迹 | 默认关闭，独立保存在本机且排除备份；仅当用户开启、来源明确允许留存时写入，可关闭或清除；不进入私人 SQLite |
| 排行榜与热评 | 按来源 capability/permission 启用；支持周期选择和实际来源数据；没有来源、许可或数据时显示真实状态，不生成排行或评论 |
| 媒体播放 | 需要来源明确提供访客播放能力及独立许可，且响应为匹配资料的 HTTPS 资源后才创建 AVKit 播放器；当前没有已核验播放来源 |

### 本地

原有私人功能集中到本地栏目：资料库支持新增、导入、搜索、分类与网格/列表；收藏和清单支持私人状态及笔记；知识库与导出提供文件交付；备份与恢复提供本机数据保护。

### 设置

设置采用多级页面，而非把全部选项平铺。

```text
设置
├── 账号管理
│   ├── 本机身份与连接状态
│   └── 授权连接管理
├── 导入或导出数据
│   ├── 导入资料
│   ├── 导出与知识库
│   └── 本机备份
├── 外观
│   ├── 应用图标（九款）
│   └── 跟随系统 / 浅色 / 深色
├── 高级设置
│   ├── 隐私保护
│   └── 存储状态
└── 关于
```

九款图标沿用现有构建生成流程与系统备用图标 API；能否在具体签名环境切换仍需真机测试。

## 功能一览

| 模块 | 已实现或候选能力 | 验收说明 |
| --- | --- | --- |
| 本地资料 | 查询、分页、分类、状态、详情、手动编辑 | 核心自动化测试通过 |
| 私人管理 | 收藏、清单、笔记、选择性保存 | 真机体验待验收 |
| 存储 | SQLite；Python 可选 PostgreSQL；迁移、维护 | 自动化测试通过 |
| 文件交换 | Markdown、JSON、CSV、PDF；紧凑 JSON | PDF 字形和设备文件交付待实测 |
| Obsidian | 本地 Markdown 等文件交付 | 不需要外部账号 |
| Notion | Python OAuth/API 候选；原生手动授权及确认写入 | 真实授权验收待完成 |
| 本机 Web | 游客只读、临时令牌保护的私人工作台、PWA 基础 | 仅本机使用 |
| 桌面及 CLI | Python 本机工具、桌面工作台 | 核心测试通过 |
| 扩展协议 | 版本化本地只读宿主协议、插件生命周期 | 尚未完成真实宿主集成 |
| 在线目录（阶段三—五） | 访客首页、通用搜索、分页/分类筛选、详情、足迹、排行、热评及许可门控播放器均由通用 ArchiveCore 模块管理 | 当前默认无已核验 Provider；不会请求 JavDB，不回退到本地或合成数据；私人保存需单独获准并由用户主动操作 |
| 外部连接 | JavDB 非官方候选接口及现有可选导航 | 未获上游许可确认，未进行真实接口验收，不作为已支持的数据来源 |

首页、搜索与详情页面均不依赖合成示例；目前因没有已核验 Provider 而显示来源不可用。搜索历史仅保存在本机；在线浏览不会读取或自动修改私人 SQLite。未实现完整跨端同步、真实宿主集成、原生浏览器 OAuth、已签名应用发布或公网服务。

## 技术架构

<div align="center">
<img src="docs/images/architecture.svg" width="100%" alt="原生和 Python 工作台、独立本地存储、选择性文件交换及知识库交付架构">
</div>

- **原生端：** SwiftUI、Swift Package、独立 SQLite、Keychain、系统文件交付。
- **Python 端：** Python 3.12+、SQLAlchemy、Alembic、SQLite / PostgreSQL、CLI、本机 Web 与 Tkinter 桌面。
- **数据交换：** 紧凑 JSON 在用户明确选择后导入；不是共享数据库或自动同步。
- **在线目录（阶段三—五）：** 访客首页、通用搜索、详情及扩展页通过原生 ArchiveCore Repository 和来源能力声明工作；默认 provider 集合为空，不访问本地 SQLite 或合成夹具作为在线回退。私人保存必须独立通过许可检查并由用户主动触发。
- **开发与交付：** GitHub Actions、XcodeGen、iPhoneOS ARM64 构建、Swift / Python / 浏览器测试。

## 快速开始

### Python 与本机 Web

```bash
git clone https://github.com/Darkspace-As/JavArchive-Connect.git
cd JavArchive-Connect
python -m venv .venv
source .venv/bin/activate
python -m pip install -e '.[pdf]'
javconnect migrate
javconnect seed-demo
javconnect serve
```

Windows 激活命令：`.venv\Scripts\activate`。

打开 `http://127.0.0.1:8765/` 浏览普通合成示例。另开终端执行 `javconnect private-web`，访问 `http://127.0.0.1:8767/`，输入终端临时令牌进入私人工作台。也可执行 `javconnect desktop`（需要 Tkinter）。已有数据库应先备份再迁移；两个 Web 服务仅供本机可信操作者使用，不可反向代理到公网。

### 文件交换

```bash
# 仅预览
javconnect compact-import --file catalog.json

# 明确保存至私人库
javconnect compact-import --file catalog.json --save

# 导出紧凑 JSON
javconnect export --all-records --format json --template compact --output portable.json --write
```

紧凑 JSON 仅交换标题、来源和编号；单次导入不超过 100 条、512 KiB，不包含账号、收藏、清单、笔记或完整数据库。Python 导出最多 500 条，跨端交换须满足接收端限制。

### 原生开发

```bash
swift test --package-path native
brew install xcodegen
bash native/scripts/prepare-assets.sh
cd native
xcodegen generate
open JavConnect.xcodeproj
```

需要 macOS 和 Xcode。原生端与 Python 数据库相互独立。

## 数据、隐私与知识库

| 项目 | 处理方式 |
| --- | --- |
| 私人资料 | 本地存储；不进入游客接口 |
| 在线浏览与搜索 | 不读取私人 SQLite、不自动保存；搜索历史仅本机存储，可关闭或清除 |
| 浏览足迹 | 默认关闭，单独本机存储；用户开启和来源 `browsingHistory` 许可缺一不可；可关闭或清除，不进入备份 |
| 收藏、笔记、清单 | 私人管理数据与外部账号隔离；解除外部授权不删除这些资料 |
| 凭据 | 原生端存 Keychain；Python 本机账户授权密文、nonce 和有效期存 SQLite，密钥单独保存 |
| 普通知识库/资料导出 | 只交付所选目录元数据；详细模板可含收藏与状态，但不含私人笔记、清单成员或凭据 |
| 原生私人备份 | 未加密 JSON；保留收藏、笔记、状态和清单；最多 500 条记录、100 个清单、10000 条成员关系、8 MiB |
| Python SQLite 备份 | 保留私人资料和账号身份；备份副本移除授权凭据行并清理数据库页，不含可用 Provider 授权 |
| 恢复 | 原生备份由用户确认后恢复至空库；Python SQLite 恢复不覆盖文件，外部账号需重新授权 |
| Obsidian | 通过明确选择的本地文件交付 |
| Notion | 仅在合法授权和明确确认后创建目标页面；真实远端测试仍待完成 |

Keychain 与文件保护不等同于完整数据库加密。Python 新建 SQLite 备份与恢复输出会从副本中移除 `account_credentials` 后执行 `VACUUM`；活动数据库保持不变，恢复后账号处于未连接状态。按旧策略生成的历史备份可能仍含加密授权记录，应继续妥善保护。不要将密码、令牌、签名证书、私钥、描述文件或真实私人数据库提交到仓库。仅导入有权处理的内容。现有非官方接口代码未经真实服务与上游许可验收，不应作为已获授权的稳定能力。项目不提供媒体播放、磁力或媒体下载。

## 工程目录

```text
JavArchive-Connect/
├── native/
│   ├── App/                 # SwiftUI 页面与系统能力
│   ├── Sources/ArchiveCore/  # 数据、存储、导出及连接模块
│   ├── Tests/               # Swift 核心测试
│   ├── UITests/             # 模拟器界面回归测试
│   └── scripts/             # 图标、设备构建
├── src/javconnect/          # Python SDK、CLI、Web、桌面
├── tests/                   # Python / 浏览器测试
├── docs/
│   ├── images/              # 原创文档示意图
│   ├── architecture/        # 架构与使用指南
│   ├── development/         # 路线图和验收标准
│   └── devlog/              # 完整开发日记
├── .github/workflows/       # CI、设备包、UI 与发行流程
├── CHANGELOG.md
├── pyproject.toml
└── README.md
```

## 测试与发布状态

| 项目 | 最新核验 |
| --- | --- |
| [Stage 7 合并后 main CI](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46311928546) | 成功；Stage 7 PR #35 的自动化检查通过 |
| [main CI 最新运行列表](https://github.com/Darkspace-As/JavArchive-Connect/actions/workflows/ci.yml?query=branch%3Amain) | 查看当前主分支 Python、PostgreSQL、wheel、browser 与 Swift/iOS Simulator 结果 |
| [iOS Product Smoke Test](https://github.com/Darkspace-As/JavArchive-Connect/actions/workflows/ios-ui.yml) | 查看模拟器 UI 工作流记录与测试结果 |
| [iOS Device Package](https://github.com/Darkspace-As/JavArchive-Connect/actions/workflows/ios-device.yml) | 查看或手动触发未签名 ARM64 IPA 构建；不等同于真机验证 |
| 实体 iPhone / iPad 签名安装 | **待测**：按用户选择跳过；不得标记为通过 |
| 真实外部接口与上游许可 | 未核验；当前无可用授权来源，本轮不访问 JavDB |
| v0.21.0 Preview | 发布前需重新核验 main 构建资产并审核准确发行载荷；不会由历史 v0.13.0 自动流程创建 |
| 正式稳定版 1.0 | 未发行；仍受真机、授权及集成验收门槛约束 |

自动化测试、构建及归档检查不能替代真机运行、安全审计和真实授权环境下的完整验收。具体门槛见 [RELEASE_CHECKLIST](docs/development/RELEASE_CHECKLIST.md)。

## 技术文档

| 分类 | 文档 |
| --- | --- |
| 总览 | [架构概览](docs/architecture/overview.md) · [原生工程](docs/architecture/native-ios.md) · [在线目录架构](docs/architecture/online-catalog.md) |
| 安装 | [iOS 构建与签名](docs/architecture/ios-installation.md) |
| 本机工作台 | [Web](docs/architecture/web-workspace.md) · [私人工作台](docs/architecture/private-web.md) |
| 数据 | [存储](docs/architecture/storage.md) · [维护](docs/architecture/maintenance.md) · [清单](docs/architecture/collections.md) |
| 知识库 | [文件交付](docs/architecture/knowledge.md) · [Notion](docs/architecture/notion-sync.md) · [原生知识库](docs/architecture/native-knowledge.md) |
| 扩展 | [宿主协议](docs/architecture/host-bridge.md) · [插件生命周期](docs/architecture/plugin-lifecycle.md) |
| 开发 | [路线图](docs/development/ROADMAP.md) · [发布验收](docs/development/RELEASE_CHECKLIST.md) |
| 更新 | [CHANGELOG](CHANGELOG.md) · [完整开发日记](docs/devlog/) · [三栏重构记录](docs/devlog/native-three-tab-redesign.md) · [在线数据重构阶段二](docs/devlog/online-data-rework-stage-02.md) · [访客首页阶段三](docs/devlog/online-data-rework-stage-03.md) · [搜索与详情阶段四](docs/devlog/online-data-rework-stage-04.md) |

## 许可与声明

本项目不是第三方服务的官方客户端。公开可见的仓库不等同于开源许可；项目许可证尚未确定，第三方依赖按各自许可处理。文档示意图为原创布局说明，不包含第三方媒体、真实账号或私人资料。

<div align="center">

**Independent · Local-first · Privacy-first**

</div>
