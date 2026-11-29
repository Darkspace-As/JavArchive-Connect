<div align="center">

# JavArchive Connect

**Independent · Extensible · Privacy-first**

连接授权资料来源、私人资料库与个人知识管理工具。

![Version](https://img.shields.io/badge/version-0.13.0-blue)
![Python](https://img.shields.io/badge/Python-3.12+-3776AB)
![Status](https://img.shields.io/badge/status-development-lightgrey)

[架构](docs/architecture/overview.md) · [路线图](docs/development/ROADMAP.md) · [更新记录](CHANGELOG.md)

</div>

## 项目介绍

JavArchive Connect（独立应用暂定名 JavConnect）是 [JavArchive](https://github.com/Darkspace-As/JavArchive) 的独立扩展工程，面向授权结构化资料、个人清单管理和知识归档。核心不依赖原项目内部数据库。查询、保存、同步和导出独立进行。

## 功能规划

| 模块 | 目标 | 状态 |
|---|---|---|
| Core / SDK | 独立数据模型与适配器契约 | 基础实现 |
| Search | 无需外部登录的本机资料、合成示例查询和详情预览 | 基础网页与 API |
| Accounts | 独立账号契约、加密凭证、状态和本机解绑 | 本机合成测试；真实授权待接入 |
| Collections | 私人收藏、清单、关注、个人状态及 JSON 选择性导入 | 本机 CLI |
| Storage | 选择性收录、SQLite / PostgreSQL | v0.4.0 SQLite / PostgreSQL CI 已通过 |
| Sync | 离线文件比较、变更审核、标题锁定、可选演示内存缓存 | 本机 CLI / API 基础 |
| Export | MD、PDF、JSON、CSV | 本机 CLI，CI 待确认 |
| Integrations | Obsidian、Notion、WebDAV | 规划 |
| Standalone | Web、PWA、SwiftUI、CLI | 本机 Web 已有，SwiftUI 基础候选 |

当前支持数据库迁移、来源 ID 去重、预览不写入、本机游客资料搜索及详情网页。可显式启用仅含合成示例的演示来源。新增本机账号授权契约与加密凭证仓库，可用合成账号测试创建、状态和退出。新增本机私人清单与收藏、选择性 JSON 文件导入和状态管理。新增离线文件差异比较、变更建议与明确接受/忽略、手动标题锁定、可选演示内存缓存。新增本机选择性文件导出。尚无真实外部来源连接、第三方登录或保存网页接口。

## 开发启动

Python 3.12+，在仓库根目录执行：

```sh
python -m venv .venv
source .venv/bin/activate
python -m pip install -e '.[dev]'
python -m javconnect migrate
python -m javconnect seed-demo
python -m pytest
python -m javconnect serve
```

打开 http://127.0.0.1:8765/ 直接进入游客搜索首页，无需账号。/health 为健康检查，/catalog 为兼容本地查询接口，/search 与 /record 为新版搜索及预览接口。可使用 python -m javconnect serve --demo-provider 显式启用合成演示来源，选择“全部已启用来源”查看合并结果。详见 [搜索契约](docs/architecture/search.md)。服务仅本机开发使用，无生产认证，不可对外暴露。Windows 使用 .venv/Scripts/activate。

## 阶段复查

详见 [阶段复查与验收清单](docs/development/STAGE_REVIEW.md)。v0.6.1 四项 CI 已通过并合并 main；v0.6.2 新增备份校验和无覆盖恢复，CI 待确认。尚未接入真实外部服务。

## 游客模式

无需登录外部账号即可浏览和查询明确允许游客访问的本机资料。外部来源若允许匿名访问，可在后续授权适配器中支持；私人账号收藏、清单等必须经授权，且不得进入游客结果。游客是应用权限概念，不等于公网开放。默认保存为私有；仅明确标记的数据可进入游客视图。没有网页写入接口。可用 `catalog-import --file example.json` 预览获准公开的非露骨资料，明确追加 `--save --guest-visible` 才新增本地游客可见资料；不改变既有记录。

数据库默认位于宿主机私有目录 ~/.javconnect/catalog.sqlite。PostgreSQL 配置与限制见 [数据库指南](docs/architecture/storage.md)。

## 账号管理（本机开发）

账号功能与游客查询完全独立。仅支持由本机操作者运行的合成授权演示，不接收真实密码、Cookie 或外部凭证。密钥初始化、账号状态及本机解绑命令见 [账号与凭证指南](docs/architecture/accounts.md)。Web 游客接口不返回账号数据。

## 收藏与清单

本机操作者无需外部账号即可创建清单、预览授权 JSON 文件并明确选择收录、维护收藏和个人状态。默认预览不创建数据库文件。详见 [收藏与清单指南](docs/architecture/collections.md)。匿名网页不暴露私人清单。使用 `note --record-id <id>` 查看笔记；`note-set --record-id <id> --file note.txt --save` 明确替换本机私人笔记。

## 保存与同步

默认不保存查询结果。可选 `serve --demo-provider --demo-cache` 启用短期合成结果缓存。已收录私人资料可从获准的本地 JSON 文件比较差异、生成待审核标题变更并明确接受或忽略；不自动新增、删除或修改公共资料。详见 [保存与同步指南](docs/architecture/sync.md)。

## 文件导出

支持 MD、JSON、CSV、PDF，提供 compact/detailed 模板；默认仅预览数量，明确指定输出和 `--write` 才生成文件，不覆盖已有笔记。PDF Unicode 需要本机字体。详见 [导出指南](docs/architecture/export.md)。

## 维护与备份

`javconnect doctor` 检查数据库结构；`javconnect backup --output ./catalog-backup.sqlite --write` 明确创建 SQLite 一致性备份，不覆盖文件。支持 `backup-verify --file` 校验当前结构备份及 `backup-restore --file ... --output ... --write` 恢复为新文件，不自动切换数据库。详见 [维护指南](docs/architecture/maintenance.md)。

## 本机私人工作台（v0.6.3–v0.6.5）

运行 `javconnect desktop` 打开可选 Tkinter 桌面窗口（需要 Python Tk 和图形环境），支持授权本地 JSON 导入预览、私人资料筛选、收藏、状态、笔记、加入清单、离线同步预览与文件导出。游客网页保持只读；窗口不监听网络。`javconnect sync-run --file snapshot.json` 预览，显式 `--save --receipt-dir ./private-runs` 生成待审核变更及私有运行回执。`javconnect export --all-records --format pdf --font ./font.ttf --render-preview` 验证内存渲染，不输出文件。中文 PDF 仍需合适字体。详见 [本机工作台](docs/architecture/local-workspace.md)。

## 知识库集成（v0.7.5）

`javconnect knowledge-export --target obsidian --all-records --output ./vault/imports` 预览，追加 `--write` 才创建 Markdown 文件。`--target notion` 仅保留为兼容旧工作流的 CSV 导出；Notion 主流程改为 `javconnect notion-login --save` 授权登录与 `javconnect notion-sync --parent-page UUID --all-records --account-id ID --write` 直接同步。相同文件跳过，冲突不覆盖；Obsidian 可明确选择 `--conflict-copy` 生成独立版本副本。桌面工作台也提供入口；Notion 官方 OAuth/API 已有候选实现，尚无真实账号端到端验收。详见 [知识库交付](docs/architecture/knowledge.md)。

## 可复用知识库配置

`javconnect knowledge-profile --target obsidian --template reference` 预览配置，明确追加 `--output profile.json --write` 保存新配置。`javconnect knowledge-export --profile profile.json --all-records --output ./imports` 仅预览；每次交付仍需明确选择资料和目录，追加 `--write` 才写入。配置不存凭证、输出路径、资料 ID 或写入权限。

## Notion 授权同步

需要操作者自己的 Notion OAuth integration 配置、Client ID/Secret 和已注册的 localhost 回调地址。密钥只在运行环境设置，不提交仓库。详情见 [Notion 同步指南](docs/architecture/notion-sync.md)。Obsidian 仅生成本地文件；Notion 主入口直接授权并写入所选页面。

## Notion 授权维护

`javconnect notion-refresh --account-id ID --save` 显式续期，`javconnect notion-pages --account-id ID --query TITLE` 列出授权页面，`javconnect notion-check --account-id ID --parent-page UUID --all-records` 只读核对同一批次是否已存在。遇到不明确的写入结果先核对再人工决定，不自动重试。详见 [Notion 同步指南](docs/architecture/notion-sync.md)。

## Notion 同步记录

升级前备份数据库，再运行 `javconnect migrate`。新建同步批次会记录本地资料 ID、账号、目标页、摘要、状态及返回页 ID；重复的同一批次不自动发送。`javconnect notion-history` 查看历史；`javconnect notion-delivery --delivery-id ID` 查看关联；`javconnect notion-reconcile --delivery-id ID --save` 只读核对远端后保存本地结果。Obsidian 继续本地文件交付。

## 主程序兼容接口（v0.8.0）

新增 `javconnect-host` 独立进程入口与版本化 JSON 请求协议，只读本机明确公开的普通资料。支持 manifest、catalog.search、catalog.detail，独立进程采用 SQLite 只读连接，不创建数据库。实际主程序尚未适配；详见 [主程序接口](docs/architecture/host-bridge.md)。

## 宿主查询客户端（v0.8.1）

`javconnect.host_client` 提供 HostClient/LocalTransport：版本检查、公开普通资料查询、分页、详情与安全错误分类。独立子进程只读已有可信本地 SQLite；不接入真实外部资料源。原主程序尚未适配。详见 [主程序接口](docs/architecture/host-bridge.md)。

## 本地插件生命周期（v0.8.2）

新增 `javconnect-plugin` 配置预览、显式创建及状态检查。默认停用；启用需加载明确配置和本地可信 SQLite 路径。`ManagedPlugin` 每次查询前校验协议，不常驻、不自动重试、不访问私人资料或凭证。详见 [生命周期指南](docs/architecture/plugin-lifecycle.md)。

## 独立 Web 工作台（v0.9.0）

备份并迁移已有数据库后，执行 `javconnect serve`，在同一设备打开 `http://127.0.0.1:8765/`。首页、资料搜索、详情、分页、关于页支持响应式布局和系统深色模式。Web 只读且不要求登录，私人操作仍使用本机桌面/CLI。不是公网服务或已可安装的 PWA。详见 [Web 工作台](docs/architecture/web-workspace.md)。

## Web 搜索体验（v0.9.1）

新增每页数量切换、会话内最多 5 条最近查询、清空记录、失败重试和分页范围提示。搜索历史仅在当前页面内存，不写浏览器存储。新增 Chromium/WebKit 浏览器 CI，实机 Safari 与 iOS 尚待验收。

## 独立私人 Web 工作台（v0.9.2–0.9.5）

运行 `javconnect private-web` 后在同一设备打开 `http://127.0.0.1:8767/`，输入终端显示的临时令牌。支持已有私人资料、收藏、清单、状态、笔记、账号状态和文件导出；Notion 已授权账号可直接同步。首次授权仍通过本机 CLI 完成。Obsidian 由浏览器下载文件，不登录。游客 `serve` 独立只读，增加 PWA manifest 与仅静态离线提示缓存。详见 [联合版本指南](docs/architecture/private-web.md)。

## 工程结构

```text
src/javconnect/       # 独立核心及 SDK 契约
tests/               # 合成测试
docs/                # 架构、路线图、开发日志
.github/workflows/   # CI
```

后续按实际功能增加应用、存储、导出与集成模块。

## 隐私与边界

默认不保存查询结果；只接入明确授权的结构化资料来源，不提供色情媒体发现、播放、下载、磁力链接或访问限制绕过。不得记录明文凭证、覆盖私人笔记或自动删除本地资料。真实 JavDB 授权接口尚未确认。测试仅使用合成资料。

## License

许可证待所有者确定，当前私有开发，不自动授予第三方资料或代码使用权。

## v0.9.6 联合版本修补

私人网页在会话到期时清空本地显示；Notion 同步使用短期一次性预览凭据与内容摘要校验，资料改变需重新预览。浏览器测试改用真实本机服务器 503 并检查 Service Worker 缓存。首次授权、PDF、导入等仍使用既有 CLI/桌面；真实设备与远程授权待验收。

## iOS 原生客户端（v0.10.0）

`native/` 是独立 SwiftUI 工程，目标 iOS/iPadOS 17+，采用 Swift Package + SQLite 和 XcodeGen 工程定义。已有原生首页、设置页、独立本地数据库与显式合成示例保存。无需 Python 服务或外部账号。当前尚未接通原 Python 数据、搜索、账号、Notion、文件导出或 IPA 签名。详见 [原生工程指南](docs/architecture/native-ios.md)。

## 原生资料库（v0.10.1）

新增原生资料标签页、按名称/编号查询、分页、详情，以及紧凑 JSON 文件预览后显式保存。每次 1–100 条、最多 512 KiB；已有相同来源/编号不覆盖。支持与 Python compact JSON 导出相同的字段结构，但不迁移账号、笔记、清单或数据库。仅获准普通非露骨本地结构化资料，无外部来源连接。详见 [原生工程指南](docs/architecture/native-ios.md)。

## 原生个人资料（v0.10.2）

新增本机单用户的收藏、状态、私人笔记、个人清单和成员管理。原生 SQLite schema v1 事务升级至 v2，保留已有资料，升级前建议备份。原生外部账号及 Keychain 尚未实现。v0.10.1 CI 四项通过，PostgreSQL 和浏览器失败且重试仍失败，日志不可取；本候选版本继续使用 PR #15，待全部验收后合并。

## 原生知识库与系统能力（v0.10.3–0.10.4）

新增原生 Markdown/JSON/CSV 文件导出、系统 FileExporter 和 ShareLink；Notion 支持用户自行创建并授权官方连接后，通过 Keychain 保存其 API 令牌，搜索授权页面并显式新增资料页面。不是完整账号 OAuth 登录；未内置客户端密钥。新增应用目录及数据库完全文件保护、受保护的本地批次占位回执；相同批次不自动重发。真实远端、Keychain 和 iOS 实机待验收。详见 [原生知识库](docs/architecture/native-knowledge.md)。

## iOS 设备候选安装包（v0.10.5）

新增 `iOS Device Package` 工作流与 `native/scripts/build-device-ipa.sh`，面向 iPhoneOS arm64 生成未签名 IPA 和 SHA256 校验文件。候选包需自行合法签名，不能直接安装；不上传证书或私钥。详见 [iOS 构建与签名指南](docs/architecture/ios-installation.md)。

## 联合发布候选（v0.11.0–v0.13.0）

v0.10.5 已通过六项 CI 和设备 IPA 构建并合并。新候选补充原生 PDF、清单改名/删除、同步回执、主题及后台遮挡、Python 私有 compact JSON 导入。`javconnect compact-import --file catalog.json` 预览；明确 `--save` 才保存。仅迁移获准普通资料的标题、来源、编号，不迁移私人笔记或凭证。详见 [发布验收清单](docs/development/RELEASE_CHECKLIST.md)。未完成原生 Notion OAuth、真实外部来源、原宿主适配、真机签名安装及完整迁移，尚不属于 1.0.0 正式发布。
