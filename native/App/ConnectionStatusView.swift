import SwiftUI
import ArchiveCore

@MainActor
struct ConnectionStatusView: View {
    @State private var state = "尚未读取"
    var body: some View {
        List {
            Section("本机身份") {
                LabeledContent("模式",value:"免登录 · 本机单用户")
                Text("浏览与编辑本机普通资料不需要注册外部账号。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Notion") {
                LabeledContent("连接凭证",value:state)
                Text("请在知识库页管理手动授权连接、选择页面和确认同步。保存凭证不代表已验证远端账号。")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("刷新状态",action:reload)
            }
            Section("隐私") {
                Text("此页不读取或显示令牌内容；不存在外部资料站点登录。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }.navigationTitle("授权连接").task { reload() }
    }
    private func reload() {
        do { state = try ConnectionVault.read() == nil ? "未配置" : "本机已保存" }
        catch { state = "暂时不可用" }
    }
}
