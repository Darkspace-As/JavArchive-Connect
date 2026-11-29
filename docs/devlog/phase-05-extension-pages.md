# 阶段五：扩展页面

## 本阶段完成内容

- 首页保留推荐默认页，新增足迹、排行榜和热评二级栏目；支持点击和横向切换。未选中的排行榜/热评页面不会提前请求。
- 足迹使用独立本机 JSON 文件，默认关闭、最多 500 条、按最近访问时间排序；可关闭新增、清除记录，并与 SQLite 私人资料分离。文件启用 iOS 完全保护并排除设备备份。用户开关不代替来源的 `browsingHistory` 许可。
- Repository/Provider 增加热门评论和播放资源协议；榜单分类与周期、热评周期、单条详情评论均绑定通用接口。UI 对无来源、未核实能力、拒绝许可、空数据和请求错误分别呈现，不提供合成在线内容。
- 播放必须同时满足访客播放能力、网络请求、展示及独立媒体播放许可；Provider 返回 HTTPS 资源且 identity 匹配后才创建 AVKit `VideoPlayer`。没有合法来源时不会请求媒体地址或创建播放器。
- 补充 ArchiveCore 权限/隔离 fixture 测试和 iOS UI 状态回归；更新在线目录架构及数据源能力报告。

## 关键修改

`native/Sources/ArchiveCore/OnlineCatalog.swift`、`CatalogProvider.swift`、`OnlineCatalogRepository.swift` 新增评论/播放契约及来源许可；`CatalogBrowsingHistory.swift` 新增隔离足迹存储。`native/App/GuestHomeView.swift`、`CatalogExtensionViews.swift`、`OnlineCatalogDetailView.swift` 和 `CatalogMediaPlayerView.swift` 实现页面绑定；`JavConnectApp.swift`、`OnlineCatalogSearchView.swift` 与 `HomeJavDBSourceLink.swift` 注入同一足迹仓库。测试分别位于 `native/Tests/ArchiveCoreTests/OnlineCatalogTests.swift`、`CatalogBrowsingHistoryTests.swift` 和 `native/UITests/FirstLaunchTests.swift`。

## 数据来源与已知限制

本阶段没有访问 JavDB 或任何外部来源；当前生产 Repository 仍无 Provider。排行榜、评论和播放虽然已有通用模块，但没有被真实上游数据验证。没有合法播放来源时，播放器不可用；本地 UI/fixture 测试不等于播放授权、服务连通或设备播放验收。签名 iPhone/iPad 与账号、年龄、订阅或 DRM 条件仍待真实授权来源及设备验证。

## 验证状态

当前云端工作区未安装 `swift` 或 `xcodebuild`，因此本机无法运行 Swift Package/Xcode 测试。提交前需运行仓库 CI，包含 `swift test --package-path native`、iOS Simulator 构建和 UI 测试；Python 回归也需记录实际结果。此处不得把代码提交或 fixture 通过描述成真实服务验收通过。
