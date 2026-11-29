import SwiftUI
import ArchiveCore

@MainActor
struct ConnectionStatusView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var state = "尚未读取"
    @State private var javdbState = "尚未读取"
    var body: some View {
        List {
            Section("本机身份") {
                LabeledContent("JavConnect 账号", value: "无需注册")
                LabeledContent("默认身份", value: "访客")
                Text("首次打开即进入访客模式；首页、本地管理和设置不依赖第三方账号。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("访客与授权边界") {
                LabeledContent("本地管理", value: "无需外部授权")
                LabeledContent("访客在线", value: "仅限来源允许的能力")
                LabeledContent("外部授权", value: "仅限对应来源范围")
                Text("访客在线功能只能使用来源实际允许匿名访问的能力；当前没有已登记的核验来源。")
                    .font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("settings.accounts.boundary.visitor")
                Text("JavDB 与 Notion 凭据分开保存在本机 Keychain；授权不会创建 JavConnect 账号，也不会自动接入当前在线目录。")
                    .font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("settings.accounts.boundary.authorization")
                Text("收藏、笔记、清单及本机 SQLite 独立于外部账号；移除外部令牌不会删除这些私人资料。")
                    .font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("settings.accounts.boundary.private")
            }
            Section("Notion") {
                LabeledContent("连接凭证",value:state)
                Text("请在知识库页管理手动授权连接、选择页面和确认同步。保存凭证不代表已验证远端账号。")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("刷新状态",action:reload)
            }
            Section("JavDB · 非官方 API") {
                LabeledContent("本机令牌", value: javdbState)
                HomeJavDBSourceLink(model: model)
                Text("账号令牌仅保存在本机 Keychain；当前搜索与详情使用通用 Repository，不会因保存令牌而自动连接 JavDB。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("隐私") {
                Text("此页不读取或显示令牌内容。JavDB 仍是未经核验的候选来源；当前没有注册已核验 Provider，搜索不会调用旧客户端。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }.navigationTitle("授权连接").task { reload() }
    }
    private func reload() {
        do { state = try ConnectionVault.read() == nil ? "未配置" : "本机已保存" }
        catch { state = "暂时不可用" }
        do { javdbState = try JavDBTokenVault.read() == nil ? "未配置" : "本机已保存" }
        catch { javdbState = "暂时不可用" }
    }
}
