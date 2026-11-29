import SwiftUI
import UIKit

@MainActor
struct AppIconPickerView: View {
    private struct Choice: Identifiable {
        let index: Int
        let title: String
        var id: String { String(format:"%02d",index) }
        var alternate: String? { index == 1 ? nil : "Icon"+id }
        var preview: String { "IconPreview"+id }
    }
    private let choices = [
        Choice(index:1,title:"淡粉闪电"),Choice(index:2,title:"双色字母"),Choice(index:3,title:"线条图案"),
        Choice(index:4,title:"柔粉三角"),Choice(index:5,title:"粉色文字"),Choice(index:6,title:"环绕星光"),
        Choice(index:7,title:"场记板"),Choice(index:8,title:"星标书签"),Choice(index:9,title:"淡粉字标")
    ]
    @State private var current: String?
    @State private var supported = false
    @State private var busy = false
    @State private var message = ""

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                Text("选择桌面图标").font(.title2.bold())
                Text("九款图标来自用户提供的参考图，默认第一款。切换不会修改资料或账号。")
                    .font(.subheadline).foregroundStyle(.secondary)
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:14),count:3),spacing:20) {
                    ForEach(choices) { item in
                        let selected = current == item.alternate
                        Button {
                            change(item)
                        } label: {
                            VStack(spacing:8) {
                                Image(item.preview).resizable().scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius:18))
                                    .overlay {
                                        RoundedRectangle(cornerRadius:18)
                                            .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.15),lineWidth:selected ? 3 : 1)
                                    }
                                Text(item.title).font(.caption).lineLimit(2)
                                if selected {
                                    Label("当前",systemImage:"checkmark.circle.fill").font(.caption2).foregroundStyle(Color.accentColor)
                                } else {
                                    Text("可选择").font(.caption2).foregroundStyle(.secondary)
                                }
                            }.frame(maxWidth:.infinity)
                        }
                        .buttonStyle(.plain)
                        .disabled(!supported || busy)
                        .accessibilityLabel(item.title)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                if busy { ProgressView() }
                if !supported {
                    Text("当前设备或安装环境不支持系统图标切换。").font(.footnote).foregroundStyle(.secondary)
                }
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
                Text("本应用为独立项目；参考图片中的第三方字样不代表官方授权或关联。")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding().frame(maxWidth:650).frame(maxWidth:.infinity)
        }
        .navigationTitle("应用图标")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            current = UIApplication.shared.alternateIconName
            supported = UIApplication.shared.supportsAlternateIcons
        }
    }
    private func change(_ choice:Choice) {
        guard supported, !busy, current != choice.alternate else { return }
        busy = true
        message = ""
        UIApplication.shared.setAlternateIconName(choice.alternate) { error in
            Task { @MainActor in
                busy = false
                current = UIApplication.shared.alternateIconName
                message = error == nil && current == choice.alternate ? "系统已确认切换" : "未能确认切换，请检查安装环境。"
            }
        }
    }
}
