import SwiftUI
import ArchiveCore

/// Bundled, read-only synthetic ordinary reference examples. Nothing is saved unless
/// the user explicitly chooses to add an item to the private local library.
private struct PreviewEntry: Identifiable {
    let id: String
    let title: String
    let category: String
    let symbol: String
    let tint: Color
    let creator: String
    let date: String
    let rating: Double
    let tags: [String]
    let description: String

    var referenceCategory: ReferenceCategory {
        switch category {
        case "建筑": return .architecture
        case "艺术": return .art
        case "历史": return .history
        case "科学": return .science
        default: return .other
        }
    }

    static let examples = [
        PreviewEntry(id:"DEMO-A01",title:"城市建筑图鉴",category:"建筑",symbol:"building.columns",tint:.teal,creator:"林间工作室",date:"2025-02-18",rating:8.8,tags:["城市","建筑","图鉴"],description:"合成建筑资料示例，用于展示图文卡片、创作者关联和详情布局。"),
        PreviewEntry(id:"DEMO-B02",title:"印象派艺术导读",category:"艺术",symbol:"paintpalette",tint:.orange,creator:"白昼美术馆",date:"2024-11-06",rating:9.1,tags:["艺术","绘画","导读"],description:"合成艺术参考资料，用于展示分类、标签和本地详情。"),
        PreviewEntry(id:"DEMO-C03",title:"博物馆展览笔记",category:"历史",symbol:"books.vertical",tint:.indigo,creator:"纸上档案室",date:"2025-01-12",rating:8.5,tags:["历史","博物馆","笔记"],description:"合成展览资料示例，不代表真实展览或真实评论。"),
        PreviewEntry(id:"DEMO-D04",title:"天文观测入门",category:"科学",symbol:"moon.stars",tint:.blue,creator:"北窗观测社",date:"2025-03-21",rating:9.3,tags:["科学","天文","入门"],description:"合成科学资料示例，用于验证离线浏览、搜索和详情信息。"),
        PreviewEntry(id:"DEMO-E05",title:"城市空间研究",category:"建筑",symbol:"building.2",tint:.gray,creator:"林间工作室",date:"2024-08-30",rating:8.2,tags:["城市","空间","研究"],description:"合成城市空间资料，用于展示网格布局与相关创作者页面。"),
        PreviewEntry(id:"DEMO-F06",title:"色彩与构图",category:"艺术",symbol:"circle.lefthalf.filled",tint:.purple,creator:"白昼美术馆",date:"2025-04-08",rating:8.7,tags:["设计","色彩","构图"],description:"合成设计参考资料，用于展示本机分类与检索。")
    ]
}

private enum PreviewSection: String, CaseIterable, Identifiable {
    case history = "足迹"
    case recommended = "推荐"
    case ranking = "排行榜"
    case reviews = "热评"
    var id: String { rawValue }
}

private struct PreviewCreator: Identifiable {
    let name: String
    var id: String { name }
}

@MainActor
struct PreviewHomeView: View {
    @ObservedObject var model: WorkspaceModel
    @Binding var selection: Int
    @State private var category = "全部"
    @State private var section: PreviewSection = .recommended
    @State private var selectedEntry: PreviewEntry?
    @State private var selectedCreator: PreviewCreator?
    @State private var sampleQuery = ""
    @State private var recentIDs: [String] = []
    @FocusState private var searchFocused: Bool

    private let categories = ["全部","建筑","艺术","历史","科学"]
    private let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: 3)
    @State private var searchVisible = false
    @State private var showCreators = false
    @State private var showCategories = false
    @State private var reviewPeriod = "上周"
    @Environment(\.colorScheme) private var colorScheme

    private var homeBackground: Color {
        colorScheme == .dark ? Color(uiColor: .systemBackground) : Color(red: 0.97, green: 0.97, blue: 0.97)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                homeHeader
                HStack(spacing: 0) {
                    ForEach(PreviewSection.allCases) { item in
                        Button {
                            section = item
                            category = "全部"
                        } label: {
                            VStack(spacing: 11) {
                                Text(item.rawValue)
                                    .font(.subheadline.weight(section == item ? .semibold : .regular))
                                    .foregroundStyle(section == item ? Color.accentColor : Color.secondary)
                                Capsule()
                                    .fill(section == item ? Color.accentColor : Color.clear)
                                    .frame(width: 34, height: 4)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .accessibilityIdentifier("home.section.\(item.id)")
                    }
                }.padding(.top, 12)
                Divider()
                if searchVisible {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("搜索内置合成资料", text: $sampleQuery)
                            .focused($searchFocused).submitLabel(.search)
                            .onSubmit { searchFocused = false }
                            .accessibilityIdentifier("home.sampleSearch")
                        Button {
                            sampleQuery = ""; searchVisible = false; searchFocused = false
                        } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel("关闭搜索")
                    }
                    .padding(11)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    .padding(12)
                }
                if section == .ranking {
                    rankingContent
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            if section == .recommended {
                                quickActions
                                HStack {
                                    Text("近期更新").font(.title2.bold())
                                    Spacer()
                                    Button("全部 ›") { category = "全部"; sampleQuery = "" }.foregroundStyle(.secondary)
                                }
                                categoryStrip
                                Text("访客浏览 · 内置演示资料")
                                    .font(.caption).foregroundStyle(.secondary)
                                    .accessibilityIdentifier("home.guest.notice")
                            }
                            if section == .reviews {
                                reviewContent
                            } else {
                                if section == .history { Text("最近浏览").font(.title2.bold()) }
                                if visibleEntries.isEmpty {
                                    ContentUnavailableView("暂无匹配资料", systemImage: "books.vertical",
                                                           description: Text(section == .history ? "本次浏览的示例将在此显示。" : "试试其他关键词或分类。"))
                                } else {
                                    LazyVGrid(columns: columns, spacing: 16) {
                                        ForEach(visibleEntries) { entry in entryCard(entry, rank: nil) }
                                    }
                                }
                            }
                            Text("内置示例不代表真实在线数据；不需要账号，也不会自动保存。")
                                .font(.caption).foregroundStyle(.secondary)
                        }.padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 20)
                            .frame(maxWidth: 920)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .background(homeBackground)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { model.open() }
            .sheet(item: $selectedEntry) { entry in
                NavigationStack {
                    PreviewEntryDetailView(model: model, entry: entry)
                        .navigationTitle("演示详情")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) { Button("完成") { selectedEntry = nil } }
                        }
                }
            }
            .sheet(item: $selectedCreator) { creator in
                NavigationStack { PreviewCreatorView(model: model, creator: creator.name) }
            }
            .sheet(isPresented: $showCreators) {
                NavigationStack {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(creatorNames, id: \.self) { name in
                                NavigationLink {
                                    PreviewCreatorView(model: model, creator: name)
                                } label: {
                                    VStack(spacing: 8) {
                                        RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.12))
                                            .aspectRatio(1, contentMode: .fit)
                                            .overlay { Image(systemName: "person.crop.circle").font(.largeTitle).foregroundStyle(Color.accentColor) }
                                        Text(name).font(.caption).foregroundStyle(.primary)
                                    }
                                }.buttonStyle(.plain)
                            }
                        }.padding(16)
                    }.navigationTitle("创作者")
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { showCreators = false } } }
                }
            }
            .confirmationDialog("选择分类", isPresented: $showCategories, titleVisibility: .visible) {
                ForEach(categories, id: \.self) { value in Button(value) { category = value } }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private var homeHeader: some View {
        HStack(spacing: 22) {
            Text("JavConnect").font(.system(size: 28, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home.title")
            Spacer(minLength: 8)
            Button {
                searchVisible = true; section = .recommended; category = "全部"
            } label: { Image(systemName: "magnifyingglass").font(.system(size: 24, weight: .medium)) }
                .accessibilityLabel("搜索").accessibilityIdentifier("home.search")
            Button { selection = 1 } label: { Image(systemName: "folder").font(.system(size: 23, weight: .medium)) }
                .accessibilityLabel("本地资料")
            Button { selection = 2 } label: { Image(systemName: "gearshape").font(.system(size: 23, weight: .medium)) }
                .accessibilityLabel("设置")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 19)
    }

    private var quickActions: some View {
        HStack(spacing: 12) {
            quickAction("全部", "rectangle.stack") { category = "全部"; sampleQuery = "" }
            quickAction("创作者", "person.crop.circle") { showCreators = true }
            quickAction("分类", "square.grid.2x2") { showCategories = true }
            quickAction("收藏", "tag") { selection = 1 }
        }
    }

    private func quickAction(_ label: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 24, weight: .medium))
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(homeBackground, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.secondary.opacity(0.16)) }
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.0 : 0.08), radius: 2, y: 2)
        }.buttonStyle(.plain)
    }

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(categories, id: \.self) { item in
                    Button { category = item } label: {
                        Text(item).font(.subheadline)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .foregroundStyle(category == item ? Color.accentColor : Color.secondary)
                            .background(category == item ? Color.accentColor.opacity(0.15) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 9))
                    }.buttonStyle(.plain).accessibilityIdentifier("home.category.\(item)")
                }
            }
        }
    }

    private var rankingContent: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                ForEach(categories, id: \.self) { item in
                    Button { category = item } label: {
                        Text(item == "全部" ? "总榜" : item).font(.subheadline)
                            .foregroundStyle(category == item ? Color.accentColor : Color.secondary)
                            .frame(maxWidth: .infinity).frame(height: 52)
                            .background(category == item ? Color(uiColor: .systemBackground) : Color.clear)
                    }.buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }.frame(width: 80).background(Color(uiColor: .secondarySystemBackground))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    Text("演示评分榜").font(.headline)
                    ForEach(Array(visibleEntries.enumerated()), id: \.element.id) { pair in
                        Button { openEntry(pair.element) } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack(alignment: .topLeading) {
                                    RoundedRectangle(cornerRadius: 10).fill(pair.element.tint.gradient)
                                        .aspectRatio(16 / 9, contentMode: .fit)
                                        .overlay { Image(systemName: pair.element.symbol).font(.system(size: 42)).foregroundStyle(.white) }
                                    Text("\(pair.offset + 1)").font(.headline).foregroundStyle(.white)
                                        .padding(8).background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                                }
                                Text(pair.element.title).font(.headline).foregroundStyle(.primary)
                                Text("\(pair.element.id) / \(pair.element.date)").font(.caption).foregroundStyle(.secondary)
                            }
                        }.buttonStyle(.plain)
                    }
                    Text("本机合成示例 · 与在线结果分离").font(.caption).foregroundStyle(.secondary)
                }.padding(14)
            }
        }
    }

    private var reviewContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(["上周", "月度", "季度", "年度", "全部"], id: \.self) { period in
                        Button { reviewPeriod = period } label: {
                            Text(period).font(.subheadline).padding(.horizontal, 12).padding(.vertical, 8)
                                .background(reviewPeriod == period ? Color.accentColor.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.35)) }
                        }.buttonStyle(.plain)
                    }
                }
            }
            ContentUnavailableView("暂无评论数据", systemImage: "text.bubble",
                                   description: Text("当前没有已验证的评论来源；不会生成虚假的社区评论。"))
        }
    }

    private var filteredExamples: [PreviewEntry] {
        let term = sampleQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return PreviewEntry.examples.filter { entry in
            (category == "全部" || entry.category == category) &&
            (term.isEmpty || entry.title.localizedCaseInsensitiveContains(term) ||
             entry.id.localizedCaseInsensitiveContains(term) || entry.creator.localizedCaseInsensitiveContains(term) ||
             entry.tags.contains(where: { $0.localizedCaseInsensitiveContains(term) }))
        }
    }

    private var visibleEntries: [PreviewEntry] {
        switch section {
        case .recommended:
            return filteredExamples.sorted { $0.date > $1.date }
        case .reviews:
            return []
        case .ranking:
            return filteredExamples.sorted { $0.rating > $1.rating }
        case .history:
            let positions = Dictionary(uniqueKeysWithValues: recentIDs.enumerated().map { ($0.element, $0.offset) })
            return filteredExamples
                .filter { positions[$0.id] != nil }
                .sorted { (positions[$0.id] ?? Int.max) < (positions[$1.id] ?? Int.max) }
        }
    }

    private var creatorNames: [String] {
        Array(Set(filteredExamples.map(\.creator))).sorted()
    }

    private var sectionTitle: String {
        switch section {
        case .history: return "最近浏览"
        case .recommended: return "探索资料"
        case .ranking: return "演示榜单"
        case .reviews: return "热评"
        }
    }

    private func openEntry(_ entry: PreviewEntry) {
        recentIDs.removeAll { $0 == entry.id }
        recentIDs.insert(entry.id, at: 0)
        recentIDs = Array(recentIDs.prefix(12))
        selectedEntry = entry
    }

    private func entryCard(_ entry: PreviewEntry, rank: Int?) -> some View {
        Button { openEntry(entry) } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topLeading) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8).fill(entry.tint.gradient)
                        Image(systemName: entry.symbol)
                            .font(.system(size: 34, weight: .medium))
                            .foregroundStyle(.white)
                    }
                    .aspectRatio(0.70, contentMode: .fit)
                    if let rank {
                        Text("\(rank)")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8))
                            .padding(7)
                    }
                }
                Text(entry.title).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(entry.id).font(.caption).foregroundStyle(Color.accentColor).lineLimit(1)
                HStack(spacing: 4) {
                    Text(entry.date).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("preview.entry.\(entry.id)")
    }

}

@MainActor
private struct PreviewEntryDetailView: View {
    @ObservedObject var model: WorkspaceModel
    let entry: PreviewEntry
    @State private var message = ""

    @State private var detailTab = "资料说明"
    @State private var expanded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(entry.title).font(.largeTitle.bold())
                    .foregroundStyle(.white)
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(entry.tint.gradient)
                    Image(systemName: entry.symbol).font(.system(size: 68, weight: .medium)).foregroundStyle(.white)
                }
                .aspectRatio(3 / 2, contentMode: .fit)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 14) {
                    LabeledContent("编号", value: entry.id)
                    LabeledContent("分类", value: entry.category)
                    LabeledContent("日期", value: entry.date)
                    LabeledContent("演示评分", value: String(format: "%.1f", entry.rating))
                    Text(entry.description).font(.subheadline)
                }
                .padding(16)
                .foregroundStyle(.white)
                .background(.black.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        Text("相关分类").foregroundStyle(.white.opacity(0.8))
                        ForEach(entry.tags, id: \.self) { tag in
                            Text(tag).font(.subheadline)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(.black.opacity(0.15), in: Capsule())
                                .foregroundStyle(.white)
                        }
                    }
                }
                Text("创作者").font(.title2.bold()).foregroundStyle(.white)
                NavigationLink {
                    PreviewCreatorView(model: model, creator: entry.creator)
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.2))
                            .frame(width: 108, height: 108)
                            .overlay { Image(systemName: "person.crop.circle").font(.system(size: 45)).foregroundStyle(.white) }
                        Text(entry.creator).font(.subheadline).foregroundStyle(.white).padding(.top, 7)
                    }
                }.buttonStyle(.plain)
                    .accessibilityIdentifier("preview.creatorLink")
                Text("相关资料").font(.title2.bold()).foregroundStyle(.white)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(PreviewEntry.examples.filter { $0.id != entry.id && ($0.creator == entry.creator || $0.category == entry.category) }) { related in
                            NavigationLink {
                                PreviewEntryDetailView(model: model, entry: related)
                                    .navigationTitle("演示详情").navigationBarTitleDisplayMode(.inline)
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    RoundedRectangle(cornerRadius: 9).fill(related.tint.gradient)
                                        .frame(width: 96, height: 132)
                                        .overlay { Image(systemName: related.symbol).font(.largeTitle).foregroundStyle(.white) }
                                    Text(related.title).font(.caption).lineLimit(1)
                                    Text(related.id).font(.caption2)
                                }.frame(width: 96, alignment: .leading).foregroundStyle(.white)
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Button {
                    saveEntry()
                } label: {
                    Label("保存到我的资料库", systemImage: "tray.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent)
                    .disabled(!model.ready)
                    .accessibilityIdentifier("preview.save")
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.white) }
                detailPanel
            }
            .padding(16)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background { Rectangle().fill(entry.tint.opacity(0.85).gradient).ignoresSafeArea() }
    }

    private var detailPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                Capsule().fill(Color.secondary).frame(width: 32, height: 4)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
            }.buttonStyle(.plain).accessibilityLabel(expanded ? "收起详情面板" : "展开详情面板")
            HStack(spacing: 0) {
                ForEach(["资料说明", "相关资料", "笔记"], id: \.self) { tab in
                    Button { detailTab = tab; expanded = true } label: {
                        VStack(spacing: 9) {
                            Text(tab).font(.subheadline)
                            Capsule().fill(detailTab == tab ? Color.accentColor : Color.clear).frame(width: 28, height: 3)
                        }.frame(maxWidth: .infinity)
                    }.buttonStyle(.plain).foregroundStyle(detailTab == tab ? Color.accentColor : Color.secondary)
                }
            }
            if expanded {
                Divider()
                switch detailTab {
                case "相关资料":
                    Text("可在上方相关资料中查看同类合成示例。")
                case "笔记":
                    Text("保存后可在本地栏目编辑私人笔记。")
                default:
                    Text(entry.description)
                }
            }
        }.padding(16)
            .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 26))
    }

    private func saveEntry() {
        do {
            let record = try LocalRecord(source: "synthetic-preview", externalID: entry.id, title: entry.title)
            let info = try ReferenceInfo(category: entry.referenceCategory, summary: entry.description)
            let inserted = try model.addReference(record, info: info)
            message = inserted ? "已保存到本机资料库。" : "这条演示资料已存在，未覆盖。"
        } catch {
            message = "保存失败，现有资料未被覆盖。"
        }
    }
}

@MainActor
private struct PreviewCreatorView: View {
    @ObservedObject var model: WorkspaceModel
    let creator: String

    private var entries: [PreviewEntry] {
        PreviewEntry.examples.filter { $0.creator == creator }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 54)).foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(creator).font(.headline)
                        Text("合成创作者资料 · 非真实人物")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)
            }
            Section("相关合成资料") {
                ForEach(entries) { entry in
                    NavigationLink {
                        PreviewEntryDetailView(model: model, entry: entry)
                            .navigationTitle("演示详情")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: entry.symbol)
                                .font(.title2).foregroundStyle(entry.tint)
                                .frame(width: 36)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.title).font(.subheadline.weight(.medium))
                                Text("\(entry.id) · \(entry.category)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("创作者资料")
        .navigationBarTitleDisplayMode(.inline)
    }
}
