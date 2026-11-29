<div align="center">

# JavArchive Connect

**Independent · Local-first · Privacy-first**

一个独立的本地资料工作台，连接资料归档、私人清单和个人知识库。

[![Version](https://img.shields.io/badge/version-v0.32.0--candidate-blue)](https://github.com/Darkspace-As/JavArchive-Connect/releases)
[![CI](https://github.com/Darkspace-As/JavArchive-Connect/actions/workflows/ci.yml/badge.svg)](https://github.com/Darkspace-As/JavArchive-Connect/actions/workflows/ci.yml)
![Python](https://img.shields.io/badge/Python-3.12%2B-3776AB)
![iOS](https://img.shields.io/badge/iOS%20%2F%20iPadOS-17%2B-555555)

[下载与版本](#下载与安装) · [快速开始](#快速开始) · [功能](#功能一览) · [技术文档](#技术文档) · [更新记录](CHANGELOG.md)

</div>

> **预览版说明**：v0.13.0 是首个公开预览候选，不是已经完成真机验收的 1.0 正式版。iOS 构建产物为未签名 IPA，需要合法签名后才能测试安装。项目仅处理明确获准的普通本地结构化资料；目前没有实际外部资料源或原宿主集成。

## 项目介绍

JavArchive Connect（应用名 JavConnect）最初作为 [JavArchive](https://github.com/Darkspace-As/JavArchive) 的独立扩展工程设计，现提供 Python SDK、命令行、本机 Web、桌面工作台及 SwiftUI 原生客户端。各端独立运行，不依赖原项目数据库；通过明确选择的本地文件进行有限资料交换。

## 功能一览

| 模块 | 已实现的能力 |
| :--- | :--- |
| 本地浏览 | 免外部账号、本地资料查询、分页、详情 |
| 私人管理 | 收藏、清单、状态、笔记、选择性保存 |
| 数据维护 | SQLite / PostgreSQL（Python）、数据库迁移、备份及验证 |
| 文件交换 | MD、JSON、CSV、PDF；紧凑 JSON 双向交换 |
| Obsidian | 本地文件导出，不登录账号 |
| Notion | Python 官方 OAuth/API 候选；原生手动授权连接令牌、页面选择与确认新增、回执 |
| Web | 游客只读、独立临时令牌私人服务、PWA 基础 |
| iOS / iPadOS | SwiftUI、独立 SQLite、Keychain、系统文件保存/分享、主题 |
| 扩展接口 | 版本化本地只读宿主协议、客户端和插件生命周期 |

以上为已提交并通过核心自动化构建的功能范围，部分系统能力、真实授权和设备运行仍须实测。未提供真实来源连接、原宿主数据接入、原生 OAuth 浏览器登录、完整私人状态跨端同步、已签名安装包或公网服务。

## 下载与安装

| 平台 | 获取方式 | 说明 |
| :--- | :--- | :--- |
| iPhone / iPad | [Releases](https://github.com/Darkspace-As/JavArchive-Connect/releases) | iOS/iPadOS 17+，未签名 ARM64 IPA；需合法签名 |
| Python / CLI | 源码或 Release wheel（如已上传） | Python 3.12+，可选 PDF 和 PostgreSQL 依赖 |
| Web / 桌面 | Python 工程 | 本机运行，不需要外部账号 |

发布工作流成功后会提供 IPA、wheel、SHA256SUMS.txt 和 BUILD-INFO.txt。若 Release 暂未生成，可使用 [已验证的 v0.13.0 临时构建产物](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46248292707/artifacts/15305062414)（GitHub 登录可能需要，2026-12-06 过期）。请勿将未签名文件理解为可以直接安装的 App Store 应用。

详细步骤：[iOS 构建与签名](docs/architecture/ios-installation.md)。

## 快速开始

### Python 与本地 Web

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

打开 http://127.0.0.1:8765/ 即可浏览合成示例。Windows 使用 `.venv\Scripts\activate` 激活环境。已有数据库先备份再迁移。

另开终端执行 `javconnect private-web`，访问 http://127.0.0.1:8767/，输入终端临时令牌进入私人工作台。桌面可选 `javconnect desktop`（需要 Tkinter）。两个 Web 服务仅供本机可信操作者使用，不可反向代理到公网。

### 本地文件交付

```bash
# 预览紧凑 JSON 导入（不写数据库）
javconnect compact-import --file catalog.json
# 明确选择保存到私人资料库
javconnect compact-import --file catalog.json --save
# 导出紧凑 JSON（已有资料、明确写入）
javconnect export --all-records --format json --template compact --output portable.json --write
```

iOS 知识库页选择资料后可保存或分享 MD、JSON、CSV、PDF。紧凑格式仅交换标题、来源和编号，每批导入最多 100 条、512 KiB，不包含账号、收藏、清单、笔记或完整数据库。Python 导出最多 500 条，跨端导出时须选择不超过 100 条且满足大小限制。

Obsidian 使用 [本地知识库交付](docs/architecture/knowledge.md)；Notion 使用 [官方授权配置](docs/architecture/notion-sync.md) 和 [原生连接指南](docs/architecture/native-knowledge.md)。真实授权操作须由有权操作者配置和确认。Python PDF 的非 ASCII 文本需要用户自己的适用字体。

### 原生开发

```bash
swift test --package-path native
brew install xcodegen
bash native/scripts/prepare-assets.sh
cd native
xcodegen generate
open JavConnect.xcodeproj
```

需要 Mac 和 Xcode。在 Xcode 选择模拟器或自己合法签名的设备。原生工程与 Python 数据库独立。

## 工程目录

```text
src/javconnect/       Python 核心、CLI、Web、桌面、宿主协议
tests/               Python 与浏览器回归测试
native/              SwiftUI、Swift Package、SQLite 核心及测试
  App/               原生界面与系统能力
  Sources/           数据模型、存储、导出与授权连接
  Tests/             Swift 核心回归测试
  scripts/           设备构建脚本
docs/
  architecture/      技术架构、配置与安装指南
  development/       路线图、验收与发布清单
  devlog/            按版本保存的开发日记
.github/workflows/   CI、设备包和预览发布工作流
CHANGELOG.md         版本更新记录
```

## 技术文档

| 文档 | 说明 |
| :--- | :--- |
| [架构总览](docs/architecture/overview.md) | 核心模块及设计 |
| [本机 Web](docs/architecture/web-workspace.md) · [私人工作台](docs/architecture/private-web.md) | 使用方法与安全边界 |
| [原生工程](docs/architecture/native-ios.md) · [iOS 安装](docs/architecture/ios-installation.md) | SwiftUI、构建与签名 |
| [知识库](docs/architecture/knowledge.md) · [Notion](docs/architecture/notion-sync.md) | 文件导出、授权与同步 |
| [宿主接口](docs/architecture/host-bridge.md) · [插件生命周期](docs/architecture/plugin-lifecycle.md) | 只读接口与本机配置 |
| [维护](docs/architecture/maintenance.md) | 数据库检查、备份和恢复 |
| [路线图](docs/development/ROADMAP.md) · [验收清单](docs/development/RELEASE_CHECKLIST.md) | 未完成事项与正式发布门槛 |
| [开发日记](docs/devlog/) · [CHANGELOG](CHANGELOG.md) | 独立保留历史，不在 README 堆叠逐版记录 |

## 测试与发布状态

v0.13.0 候选的六项 [常规 CI](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46248292722) 和 [iPhoneOS ARM64 设备构建](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46248292707) 均通过。它们不替代真机安装、实际授权、完整隐私审计或真实宿主兼容性验收。

预览版允许用户对已实现的本地功能进行测试。待完整验收后再确定 1.0.0 正式版本。

## 隐私与使用边界

查询默认不持久化；私人资料不进入游客接口。仅导入有权处理的普通非露骨结构化资料。项目不提供色情媒体发现、播放、下载、磁力链接、访问限制绕过或真实外部来源连接。不要上传账号密码、API 令牌、私钥、签名证书、描述文件或真实私人数据库；Keychain 和文件保护并不等同于完整数据库加密。

## License

公开仓库不等于开源许可。许可证仍由仓库所有者确定，未授予额外再分发或修改许可。第三方依赖遵守各自许可证。

## 原生体验重构（v0.14.0 候选）

新增原创 AppIcon 的确定性生成流程、离线只读合成普通资料卡片、分类演示和首页快捷入口，不自动写入用户数据库。设备打包检查编译后的图标名和 Assets.car。仅面向合法授权的普通资料；真实外部来源、原宿主集成和真机安装不在本次已实现范围内。详见 [原生产品设计约定](docs/development/NATIVE_PRODUCT_BRIEF.md)。新 CI 尚待验证。

### v0.15.0 候选：应用图标与外观

设置 → 外观 → 应用图标，九款用户提供的参考图按原顺序排列，默认淡粉闪电。使用 iOS 系统备用图标 API；切换支持取决于设备及签名安装环境。统一淡玫瑰色主题（适配浅色/深色）。仓库保存压缩参考图，构建裁切并放大为不透明 RGB 图标，非原生 1024px 画质。部分图案含第三方标识，项目并非其官方客户端。新 CI 与真机待验收。

## 原生产品体验（v0.20.0 联合候选）

- 本地首页展示已保存的普通资料，并保留独立只读合成示例；新增手动录入、分类/简介、网格与列表、查询及分类/收藏/状态筛选。
- 私人备份包含本地记录、简介、收藏、状态、笔记和清单关系；未加密 JSON，限 500 条记录、100 个清单、10000 条成员关系、8 MiB，仅明确恢复至空库，不包含凭证或回执。
- 设置中选择九款图标、查看本机身份和 Notion 连接状态，知识库导出支持检索。保留现有授权连接方式，不等同 OAuth 登录。
- 新增真实模拟器 UI 冒烟工作流，仍需 CI 和实际签名设备验收。插件协议保持现有本机只读普通资料范围，不宣称真实宿主已集成。

详见 [联合候选验收](docs/development/PRODUCT_ACCEPTANCE_v0.20.0.md)。正式 v1.0.0 未发布。

## v0.32.0 在线档案候选

原生首页默认请求美国国会图书馆 Selections from the National Film Registry 官方公开 JSON API；不要求用户账号或 API 密钥。支持在线档案关键词查询、分页、缩略图、检索结果详情、会话足迹、明确保存及加入本地收藏。旧本地功能和九款图标保留。源为精选历史电影档案，不是商业影视数据库或 JAVDB；不提供成人内容发现、播放、排行榜、评论或来源账号登录。在线请求由固定域名及集合路径限制，缓存仅在本次会话中。详情仅使用搜索结果投影。真实联网验证、CI、真机、完整 OAuth 和宿主适配仍待验收。详见 [在线档案架构](docs/architecture/online-film-registry.md)。
