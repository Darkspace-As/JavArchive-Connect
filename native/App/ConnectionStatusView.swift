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
                LabeledContent("模式",value:"本机单用户 · 外部账号可选")
                Text("浏览与编辑本机资料不需要外部账号；在线搜索独立于本机资料库。")
                    .font(.footnote).foregroundStyle(.secondary)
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
