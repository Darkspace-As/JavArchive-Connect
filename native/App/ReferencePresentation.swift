import SwiftUI
import ArchiveCore

extension ReferenceCategory {
    var label: String {
        switch self {
        case .architecture: return "建筑"
        case .art: return "艺术"
        case .history: return "历史"
        case .science: return "科学"
        case .literature: return "文学"
        case .other: return "其他"
        }
    }
    var symbol: String {
        switch self {
        case .architecture: return "building.columns"
        case .art: return "paintpalette"
        case .history: return "books.vertical"
        case .science: return "atom"
        case .literature: return "book"
        case .other: return "doc.text"
        }
    }
    var tint: Color {
        switch self {
        case .architecture: return .teal
        case .art: return .orange
        case .history: return .brown
        case .science: return .indigo
        case .literature: return .purple
        case .other: return .gray
        }
    }
}

struct ReferenceCover: View {
    let title: String
    let category: ReferenceCategory
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius:12).fill(category.tint.gradient)
            VStack(spacing:12) {
                Image(systemName:category.symbol).font(.system(size:30,weight:.medium))
                Text(title).font(.caption.weight(.medium)).lineLimit(3)
                    .multilineTextAlignment(.center)
            }.foregroundStyle(.white).padding(10)
        }.aspectRatio(3/4,contentMode:.fit).accessibilityHidden(true)
    }
}

@MainActor
struct AddReferenceView: View {
    @ObservedObject var model: WorkspaceModel
    var onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var source = ""
    @State private var identifier = ""
    @State private var category = ReferenceCategory.other
    @State private var summary = ""
    @State private var message = ""
    var body: some View {
        NavigationStack {
            Form {
                Section("普通资料") {
                    TextField("标题",text:$title)
                    TextField("来源",text:$source)
                    TextField("编号",text:$identifier).textInputAutocapitalization(.never)
                    Picker("分类",selection:$category) {
                        ForEach(ReferenceCategory.allCases) { Text($0.label).tag($0) }
                    }
                }
                Section("简介") {
                    TextEditor(text:$summary).frame(minHeight:100)
                    Text("仅添加你有权处理的普通参考资料。不会连接外部服务。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
            }.navigationTitle("新增资料")
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("保存") {
                            do {
                                let record = try LocalRecord(source:source.trimmingCharacters(in:.whitespacesAndNewlines),
                                    externalID:identifier.trimmingCharacters(in:.whitespacesAndNewlines),
                                    title:title.trimmingCharacters(in:.whitespacesAndNewlines))
                                let info = try ReferenceInfo(category:category,summary:summary)
                                guard try model.addReference(record,info:info) else {
                                    message = "相同来源和编号已存在，未覆盖。"; return
                                }
                                onSaved(); dismiss()
                            } catch { message = "未保存，请检查必填字段和长度。" }
                        }.disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || source.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || identifier.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }
                }
        }
    }
}
