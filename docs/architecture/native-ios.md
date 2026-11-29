# v0.10.0 原生 iOS 工程

本阶段建立独立 SwiftUI 基础，仅面向有权处理的普通非露骨本地结构化资料。不是 WebView 套壳。最低目标 iOS/iPadOS 17，Swift Package 支持 macOS 14+ 的核心测试。现有 Python、Web、PWA、CLI 和桌面功能继续保留。

## macOS 开发环境

安装 Xcode（支持 iOS 17 以上 SDK）和 XcodeGen，命令行选择正确的 Xcode。由仓库根目录运行：

```sh
swift test --package-path native
brew install xcodegen
cd native
xcodegen generate
open JavConnect.xcodeproj
```

Xcode 内选择 iPhone 或 iPad 模拟器运行 JavConnect scheme。工程由 project.yml 生成，不提交生成的 xcodeproj 或构建目录。bundle ID 暂定 org.javconnect.local，真实签名前由操作者配置独立 ID 与签名团队。CI 仅运行核心测试并构建 unsigned simulator target，不能用于真机安装，也不产生 IPA。

## 模块

- ArchiveCore：独立 Swift 资料模型、输入验证、SQLite 本地库、显式添加、不覆盖重复身份、读取及版本检查。
- CSQLite：SQLite SDK 的最小 C module shim。
- App：SwiftUI TabView、首页、设置、数据库状态与数量、明确确认后保存一条合成示例。
- Tests：输入验证、持久化、重复保护、未知数据库拒绝。

原生库位于设备应用沙盒 Application Support/JavConnectNative/native.sqlite，application_id 与 user_version 区分原生 schema。它不是 Python 数据库，禁止用原生库直接打开 Python 数据库文件；跨端导入和迁移须另行定义及验证。当前没有网络、外部账号、Keychain、真实来源、Notion、Obsidian、跨端同步或正式用户资料搜索界面。沙盒不等于加密；本轮未实现独立文件保护策略或凭证保存。

## 验收

v0.9.6 五项 CI 已通过并合并。新增 macOS 任务执行 Swift 单元测试、生成工程、构建通用 iOS 模拟器目标。新 CI 尚待确认；未运行 iOS 模拟器界面、未签名、未产生 IPA、未进行实体 iPhone/iPad 验收。

下一阶段计划开发原生查询/详情、明确选择的本地普通资料导入；随后开发私人资料管理、Keychain、Obsidian 文件交付及 Notion 官方授权同步。

## v0.10.1 原生资料浏览与文件导入

资料标签页按标题/编号查询，每页 24 条，稳定排序并用额外一条记录判断后续页。SQLite 参数绑定和 instr 字面匹配，不接受 SQL/通配符；ASCII 大小写不敏感，非 ASCII 字符按原字面匹配，不提供全文分词。打开详情仅显示本地标题、来源和编号。选择本地 JSON 文件先在内存解析和展示全部条目，再明确确认保存或取消；不自动导入。限 512 KiB、1–100 条、版本 1；字段仅 source、external_id、title。Foundation JSONSerialization 不提供重复 JSON 键拒绝保证，格式不用于验证第三方真实性。仅导入可信操作者自己有权处理的普通非露骨资料。

示例：

```json
{"schema_version":1,"records":[{"source":"fixture","external_id":"M-1","title":"博物馆示例"}]}
```

Python compact JSON 导出具有同样的字段结构；不支持 reference/detailed 格式、私人笔记、账号、清单、原始数据库迁移或自动同步。批量保存事务内只插入缺失身份，不覆盖旧标题；文件内重复身份拒绝，现有身份跳过。原生库仍使用 schema v1，未改表。系统文件选择器按用户选择读取，不保留文件访问书签。新 Swift 测试和 CI 待确认；未运行实体 iOS，未生成签名 IPA。

## v0.10.2 原生个人资料

原生 SQLite schema v1 升级为 v2：在已有 local_records 添加 favorite/status/note，创建 local_lists 与 local_list_items，启用外键约束；初始化/升级事务内完成，失败回滚。升级前备份原生数据库，旧版本不能直接打开 v2；不提供降级。详情页明确操作收藏、状态和笔记，笔记最多 4000 Unicode 标量，条件更新拒绝旧值冲突；个人页分页查看收藏和清单、创建清单、加入成员并确认移出，移出不删除资料。重复加入无额外记录。仅单设备本地单用户，不是多用户身份认证，暂无清单改名/删除、账号接入、Keychain 或数据库加密。现有 Python 数据库不变。v0.10.1 CI 的 PostgreSQL/browser 两次失败，日志不可取；未合并，联合版本 CI 待确认；没有实机或 IPA。

## v0.10.3–v0.10.4

原生知识库交付和设备保护见 [原生知识库指南](native-knowledge.md)。仍是单设备本机工作台；不内置 OAuth 客户端密钥，首次 Notion 浏览器登录尚未实现。联合 CI 待确认。
