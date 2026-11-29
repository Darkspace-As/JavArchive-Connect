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
    @State private var saved: [LocalRecord] = []
    @State private var savedInfo: [LocalRecord.Identity: ReferenceInfo] = [:]
    @State private var sampleQuery = ""
    @State private var recentIDs: [String] = []
    @State private var localError = false
    @State private var javdbStatus = "正在读取"
    @FocusState private var searchFocused: Bool

    private let categories = ["全部","建筑","艺术","历史","科学"]
    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 12)]

    private var javdbHasToken: Bool { javdbStatus == "令牌已保存" }
    private var javdbActionTitle: String {
        if javdbHasToken { return "JavDB 只读目录" }
        if javdbStatus == "Keychain 暂不可用" { return "检查 JavDB 连接状态" }
        return "连接 JavDB 账号"
    }
    private var javdbActionHint: String {
        if javdbHasToken { return "令牌已保存" }
        if javdbStatus == "Keychain 暂不可用" { return "本机凭据不可读" }
        return "可选"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("本机合成示例 · 与在线结果分离")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    NavigationLink {
                        if javdbHasToken {
                            JavDBCatalogView(model: model)
                        } else {
                            JavDBConnectionView(onStatusChange: { loadJavDBStatus() })
                        }
                    } label: {
                        HStack {
                            Label(javdbActionTitle, systemImage: "network")
                            Spacer()
                            Text(javdbActionHint)
                                .font(.caption).foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .padding()
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home.javdb")

                    HStack(spacing: 0) {
                        ForEach(PreviewSection.allCases) { item in
                            Button { section = item } label: {
                                VStack(spacing: 9) {
                                    Text(item.rawValue)
                                        .font(.subheadline.weight(section == item ? .semibold : .regular))
                                        .foregroundStyle(section == item ? Color.accentColor : Color.secondary)
                                    Capsule()
                                        .fill(section == item ? Color.accentColor : Color.clear)
                                        .frame(height: 3)
                                }
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("home.section.\(item.id)")
                        }
                    }
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.secondary.opacity(0.15)).frame(height: 0.5) }

                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("搜索内置合成资料", text: $sampleQuery)
                            .focused($searchFocused)
                            .submitLabel(.search)
                            .onSubmit { searchFocused = false }
                            .accessibilityIdentifier("home.sampleSearch")
                        if !sampleQuery.isEmpty {
                            Button { sampleQuery = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                .accessibilityLabel("清除搜索")
                        }
                    }
                    .padding(11)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))

                    if !model.ready {
                        HStack {
                            Text(model.state).foregroundStyle(.secondary)
                            Spacer()
                            Button("重试", action: model.open)
                        }
                    } else {
                        Button { selection = 1 } label: {
                            HStack {
                                Label("我的本地资料", systemImage: "folder")
                                Spacer()
                                Text("\(model.count) 条").foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                            .padding()
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }

                    if !saved.isEmpty {
                        HStack {
                            Text("我的资料").font(.title2.bold())
                            Spacer()
                            Button("全部") { selection = 1 }
                        }
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(saved) { record in
                                NavigationLink {
                                    PersonalRecordView(model: model, record: record)
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ReferenceCover(title: record.title, category: savedInfo[record.id]?.category ?? .other)
                                        Text(record.title).font(.subheadline.weight(.medium)).lineLimit(2)
                                        Text(record.externalID).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if localError { Text("暂时无法读取本机资料").font(.footnote).foregroundStyle(.secondary) }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(categories, id: \.self) { item in
                                Button { category = item } label: {
                                    Text(item)
                                        .font(.subheadline)
                                        .padding(.horizontal, 15)
                                        .padding(.vertical, 9)
                                        .background(category == item ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.08), in: Capsule())
                                        .foregroundStyle(category == item ? Color.accentColor : Color.primary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("home.category.\(item)")
                            }
                        }
                    }

                    if section == .recommended, let featured = filteredExamples.first {
                        Button { openEntry(featured) } label: {
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 18).fill(featured.tint.gradient)
                                HStack {
                                    VStack(alignment: .leading, spacing: 9) {
                                        Text("今日推荐 · 合成示例")
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 9).padding(.vertical, 5)
                                            .background(.white.opacity(0.2), in: Capsule())
                                        Text(featured.title).font(.title2.bold()).lineLimit(2)
                                        Text("\(featured.category) · \(featured.creator)")
                                            .font(.subheadline).foregroundStyle(.white.opacity(0.9)).lineLimit(1)
                                    }
                                    Spacer(minLength: 8)
                                    Image(systemName: featured.symbol)
                                        .font(.system(size: 48, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.9))
                                }
                                .foregroundStyle(.white)
                                .padding(18)
                            }
                            .frame(height: 150)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home.featured")
                    }

                    HStack(alignment: .firstTextBaseline) {
                        Text(sectionTitle).font(.title2.bold())
                        Spacer()
                        if section == .ranking {
                            Text("仅按合成评分排序").font(.caption).foregroundStyle(.secondary)
                        }
                    }

                    if visibleEntries.isEmpty {
                        ContentUnavailableView {
                            Label(section == .history ? "暂无浏览足迹" : "暂无匹配资料", systemImage: "books.vertical")
                        } description: {
                            Text(section == .history ? "足迹只保存在当前页面内存中。" : "试试其他关键词或分类。")
                        }
                    } else {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(Array(visibleEntries.enumerated()), id: \.element.id) { pair in
                                entryCard(pair.element, rank: section == .ranking ? pair.offset + 1 : nil)
                            }
                        }
                    }

                    HStack {
                        Text("创作者").font(.title2.bold())
                        Spacer()
                        Text("合成资料").font(.caption).foregroundStyle(.secondary)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(creatorNames, id: \.self) { name in
                                Button { selectedCreator = PreviewCreator(name: name) } label: {
                                    VStack(spacing: 8) {
                                        Image(systemName: "person.crop.circle.fill")
                                            .font(.system(size: 42)).foregroundStyle(Color.accentColor)
                                        Text(name).font(.caption.weight(.medium)).lineLimit(1)
                                    }
                                    .frame(width: 104)
                                    .padding(.vertical, 12)
                                    .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Text("所有演示条目、创作者与评分均为合成数据。浏览为只读；仅在详情中明确点击保存，才会写入你的本地资料库。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: 920)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("JavConnect")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { model.open(); loadSaved(); loadJavDBStatus() }
            .onChange(of: model.count) { _, _ in loadSaved() }
            .refreshable { loadSaved() }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { searchFocused = true } label: { Image(systemName: "magnifyingglass") }
                        .accessibilityLabel("搜索")
                    Button { selection = 2 } label: { Image(systemName: "heart") }
                        .accessibilityLabel("收藏与清单")
                    Button { selection = 4 } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("设置")
                }
            }
            .sheet(item: $selectedEntry) { entry in
                NavigationStack {
                    PreviewEntryDetailView(model: model, entry: entry)
                        .navigationTitle("演示详情")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完成") { selectedEntry = nil }
                            }
                        }
                }
            }
            .sheet(item: $selectedCreator) { creator in
                NavigationStack {
                    PreviewCreatorView(model: model, creator: creator.name)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完成") { selectedCreator = nil }
                            }
                        }
                }
            }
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
            return filteredExamples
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
                        RoundedRectangle(cornerRadius: 12).fill(entry.tint.gradient)
                        Image(systemName: entry.symbol)
                            .font(.system(size: 34, weight: .medium))
                            .foregroundStyle(.white)
                    }
                    .aspectRatio(3 / 4, contentMode: .fit)
                    if let rank {
                        Text("\(rank)")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8))
                            .padding(7)
                    }
                }
                Text(entry.title).font(.subheadline.weight(.medium)).lineLimit(2)
                Text(entry.id).font(.caption).foregroundStyle(Color.accentColor).lineLimit(1)
                HStack(spacing: 4) {
                    Text(entry.category).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(String(format: "%.1f", entry.rating))
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("preview.entry.\(entry.id)")
    }

    private func loadSaved() {
        do {
            let catalog = try model.catalog()
            let records = try catalog.records(limit: 6)
            savedInfo = Dictionary(uniqueKeysWithValues: try records.map { ($0.id, try catalog.referenceInfo(for: $0)) })
            saved = records
            localError = false
        } catch {
            saved = []
            savedInfo = [:]
            localError = model.ready
        }
    }

    private func loadJavDBStatus() {
        do { javdbStatus = try JavDBTokenVault.read() == nil ? "未配置" : "令牌已保存" }
        catch { javdbStatus = "Keychain 暂不可用" }
    }
}

@MainActor
private struct PreviewEntryDetailView: View {
    @ObservedObject var model: WorkspaceModel
    let entry: PreviewEntry
    @State private var message = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(entry.title).font(.largeTitle.bold())
                NavigationLink {
                    PreviewCreatorView(model: model, creator: entry.creator)
                } label: {
                    Label(entry.creator, systemImage: "person.crop.circle")
                }
                .accessibilityIdentifier("preview.creatorLink")

                ZStack {
                    RoundedRectangle(cornerRadius: 16).fill(entry.tint.gradient)
                    Image(systemName: entry.symbol).font(.system(size: 54, weight: .medium)).foregroundStyle(.white)
                }
                .frame(height: 190)
                .accessibilityHidden(true)

                LabeledContent("编号", value: entry.id)
                LabeledContent("分类", value: entry.category)
                LabeledContent("日期", value: entry.date)
                LabeledContent("演示评分", value: String(format: "%.1f", entry.rating))
                Text(entry.description).font(.body)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(entry.tags, id: \.self) { tag in
                            Text(tag).font(.caption)
                                .padding(.horizontal, 11).padding(.vertical, 7)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                        }
                    }
                }
                Button {
                    saveEntry()
                } label: {
                    Label("保存到我的资料库", systemImage: "tray.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.ready)
                .accessibilityIdentifier("preview.save")
                Text("只有点击保存后才会写入本机数据库；可在个人资料页加入清单或管理收藏。")
                    .font(.footnote).foregroundStyle(.secondary)
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
            .padding(18)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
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
