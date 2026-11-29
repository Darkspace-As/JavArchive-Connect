import SwiftUI
import ArchiveCore

/// Bundled, read-only synthetic ordinary reference examples, never inserted automatically.
struct PreviewEntry: Identifiable {
    let id: String
    let title: String
    let category: String
    let symbol: String
    let tint: Color
    let description: String

    static let examples = [
        PreviewEntry(id:"DEMO-A01",title:"城市建筑图鉴",category:"建筑",symbol:"building.columns",tint:.teal,description:"合成建筑资料示例，用于展示图文卡片及详情布局。"),
        PreviewEntry(id:"DEMO-B02",title:"印象派艺术导读",category:"艺术",symbol:"paintpalette",tint:.brown,description:"合成艺术参考资料，用于展示分类与本地详情。"),
        PreviewEntry(id:"DEMO-C03",title:"博物馆展览笔记",category:"历史",symbol:"books.vertical",tint:.indigo,description:"合成展览资料示例，不代表真实展览。"),
        PreviewEntry(id:"DEMO-D04",title:"天文观测入门",category:"科学",symbol:"moon.stars",tint:.blue,description:"合成科学资料示例，用于验证离线浏览。"),
        PreviewEntry(id:"DEMO-E05",title:"城市空间研究",category:"建筑",symbol:"building.2",tint:.gray,description:"合成城市空间资料，用于展示网格布局。"),
        PreviewEntry(id:"DEMO-F06",title:"色彩与构图",category:"艺术",symbol:"circle.lefthalf.filled",tint:.purple,description:"合成设计参考资料，用于展示系统主题。")
    ]
}

@MainActor
struct PreviewHomeView: View {
    @ObservedObject var model: WorkspaceModel
    @Binding var selection: Int
    @State private var category = "全部"
    @State private var selected: PreviewEntry?
    @State private var saved: [LocalRecord] = []
    @State private var savedInfo: [LocalRecord.Identity: ReferenceInfo] = [:]
    @State private var sampleQuery = ""
    @State private var localError = false
    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 12)]
    private let categories = ["全部","建筑","艺术","历史","科学"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 10) {
                        shortcut("资料库", "magnifyingglass", 1)
                        shortcut("个人", "heart", 2)
                        shortcut("知识库", "square.and.arrow.up", 3)
                        shortcut("设置", "gearshape", 4)
                    }
                    if !model.ready {
                        VStack(alignment: .leading) {
                            Text(model.state).foregroundStyle(.secondary)
                            Button("重试", action: model.open)
                        }
                    } else {
                        Button { selection = 1 } label: {
                            HStack {
                                Label("我的本地资料", systemImage: "folder")
                                Spacer()
                                Text("\(model.count) 条").foregroundStyle(.secondary)
                                Image(systemName:"chevron.right").foregroundStyle(.secondary)
                            }.padding().background(.thinMaterial, in: RoundedRectangle(cornerRadius:14))
                        }.buttonStyle(.plain)
                    }
                    if !saved.isEmpty {
                        HStack {
                            Text("我的资料").font(.title2.bold())
                            Spacer()
                            Button("全部") { selection = 1 }
                        }
                        LazyVGrid(columns:columns,spacing:16) {
                            ForEach(saved) { record in
                                NavigationLink {
                                    PersonalRecordView(model:model,record:record)
                                } label: {
                                    VStack(alignment:.leading,spacing:6) {
                                        ReferenceCover(title:record.title,category:savedInfo[record.id]?.category ?? .other)
                                        Text(record.title).font(.subheadline.weight(.medium)).lineLimit(2)
                                        Text(record.externalID).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }.frame(maxWidth:.infinity,alignment:.leading)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    if localError { Text("暂时无法读取本机资料").font(.footnote).foregroundStyle(.secondary) }
                    VStack(alignment:.leading, spacing:6) {
                        Text("离线演示资料").font(.title2.bold())
                        Text("内置合成普通资料 · 只读 · 不自动保存").font(.caption).foregroundStyle(.secondary)
                    }
                    TextField("搜索内置演示资料",text:$sampleQuery)
                        .padding(10).background(.thinMaterial,in:RoundedRectangle(cornerRadius:10))
                        .accessibilityIdentifier("home.sampleSearch")
                    ScrollView(.horizontal, showsIndicators:false) {
                        HStack(spacing:8) {
                            ForEach(categories,id:\.self) { item in
                                Button { category = item } label: {
                                    Text(item).font(.subheadline)
                                        .padding(.horizontal,14).padding(.vertical,8)
                                        .background(category == item ? Color.accentColor.opacity(0.13) : Color.secondary.opacity(0.08), in: Capsule())
                                        .foregroundStyle(category == item ? Color.accentColor : Color.primary)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    LazyVGrid(columns:columns,spacing:16) {
                        ForEach(filteredExamples) { entry in
                            Button { selected = entry } label: {
                                VStack(alignment:.leading,spacing:6) {
                                    cover(entry)
                                    Text(entry.title).font(.subheadline.weight(.medium)).lineLimit(2)
                                    Text(entry.id).font(.caption).foregroundStyle(.secondary)
                                }.frame(maxWidth:.infinity,alignment:.leading)
                            }.buttonStyle(.plain)
                        }
                    }
                    if filteredExamples.isEmpty { Text("未找到匹配的演示资料").foregroundStyle(.secondary) }
                    Text("导入自己的获准普通资料，请进入资料库。演示资料与私人数据库完全独立。")
                        .font(.footnote).foregroundStyle(.secondary)
                }.padding(.horizontal,16).padding(.vertical,12).frame(maxWidth:900).frame(maxWidth:.infinity)
            }
            .navigationTitle("JavConnect")
            .onAppear { model.open(); loadSaved() }
            .onChange(of:model.count) { _,_ in loadSaved() }
            .refreshable { loadSaved() }
            .toolbar {
                ToolbarItem(placement:.topBarTrailing) {
                    Button { selection = 4 } label: { Image(systemName:"gearshape") }.accessibilityLabel("设置")
                }
            }
            .sheet(item:$selected) { entry in
                NavigationStack {
                    ScrollView {
                        VStack(alignment:.leading,spacing:18) {
                            cover(entry).frame(maxWidth:260).frame(maxWidth:.infinity)
                            Text(entry.title).font(.largeTitle.bold())
                            LabeledContent("编号",value:entry.id)
                            LabeledContent("分类",value:entry.category)
                            Text(entry.description)
                            Text("内置合成示例 · 无外部来源").font(.caption).foregroundStyle(.secondary)
                        }.padding()
                    }.navigationTitle("演示详情").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement:.confirmationAction) { Button("完成") { selected = nil } } }
                }
            }
        }
    }

    private var filteredExamples: [PreviewEntry] {
        let term = sampleQuery.trimmingCharacters(in:.whitespacesAndNewlines)
        return PreviewEntry.examples.filter {
            (category == "全部" || $0.category == category) &&
            (term.isEmpty || $0.title.localizedCaseInsensitiveContains(term) || $0.id.localizedCaseInsensitiveContains(term))
        }
    }

    private func loadSaved() {
        do {
            let catalog = try model.catalog()
            let records = try catalog.records(limit:6)
            savedInfo = Dictionary(uniqueKeysWithValues:try records.map { ($0.id,try catalog.referenceInfo(for:$0)) })
            saved = records; localError = false
        } catch { saved = []; savedInfo = [:]; localError = model.ready }
    }

    private func shortcut(_ title:String,_ symbol:String,_ tab:Int) -> some View {
        Button { selection = tab } label: {
            VStack(spacing:8) {
                Image(systemName:symbol).font(.title2)
                Text(title).font(.caption)
            }.frame(maxWidth:.infinity).padding(.vertical,14)
                .background(.thinMaterial,in:RoundedRectangle(cornerRadius:12))
        }.buttonStyle(.plain).accessibilityLabel(title)
    }

    private func cover(_ entry: PreviewEntry) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius:12).fill(entry.tint.gradient)
            Image(systemName:entry.symbol).font(.system(size:36,weight:.medium)).foregroundStyle(.white)
        }.aspectRatio(3/4,contentMode:.fit).accessibilityHidden(true)
    }
}
