import SwiftUI
import Foundation
import ArchiveCore

private extension RecordStatus {
    var label: String {
        switch self {
        case .planned: return "计划"
        case .inProgress: return "进行中"
        case .completed: return "完成"
        case .archived: return "归档"
        }
    }
}

@MainActor
struct PersonalRecordView: View {
    @ObservedObject var model: WorkspaceModel
    let record: LocalRecord
    @State private var favorite = false
    @State private var status = RecordStatus.planned
    @State private var note = ""
    @State private var original = ""
    @State private var ready = false
    @State private var message = ""
    @State private var lists: [LocalList] = []
    @State private var listOffset = 0
    @State private var originalInfo: ReferenceInfo?
    @State private var category = ReferenceCategory.other
    @State private var summary = ""

    var body: some View {
        List {
            Section {
                ReferenceCover(title:record.title,category:category)
                    .frame(maxWidth:220).frame(maxWidth:.infinity)
                    .listRowInsets(EdgeInsets(top:12,leading:12,bottom:12,trailing:12))
                Text(record.title).font(.title2.bold()).textSelection(.enabled)
                LabeledContent("来源", value: record.source)
                LabeledContent("编号", value: record.externalID)
            }
            Section("分类与简介") {
                Picker("分类",selection:$category) {
                    ForEach(ReferenceCategory.allCases) { Text($0.label).tag($0) }
                }.disabled(!ready)
                TextEditor(text:$summary).frame(minHeight:80).disabled(!ready)
                Button("保存资料信息") {
                    perform {
                        guard let originalInfo else { throw CatalogError.storageUnavailable }
                        let edited = try ReferenceInfo(category:category,summary:summary)
                        try model.catalog().setReferenceInfo(record,info:edited,expected:originalInfo)
                        self.originalInfo = edited
                    }
                }.disabled(!ready || (originalInfo?.category == category && originalInfo?.summary == summary))
            }
            Section("个人管理") {
                Button(favorite ? "取消收藏" : "收藏", systemImage: favorite ? "heart.fill" : "heart") {
                    perform {
                        try model.catalog().setFavorite(record, enabled: !favorite)
                        favorite.toggle()
                    }
                }.disabled(!ready)
                Picker("状态", selection: $status) {
                    ForEach(RecordStatus.allCases) { item in Text(item.label).tag(item) }
                }.disabled(!ready)
                Button("保存状态") {
                    perform { try model.catalog().setStatus(record, status: status) }
                }.disabled(!ready)
            }
            Section("私人笔记") {
                TextEditor(text: $note).frame(minHeight: 100).disabled(!ready)
                Button("保存笔记") {
                    perform {
                        try model.catalog().setNote(record, note: note, expected: original)
                        original = note
                    }
                }.disabled(!ready || note == original)
                Button("重新读取（放弃未保存修改）", action: reload)
            }
            Section("加入个人清单") {
                ForEach(lists.prefix(24)) { item in
                    Button(item.name) {
                        perform { try model.catalog().addToList(record, list: item) }
                    }.disabled(!ready)
                }
                HStack {
                    Button("上一页") { listOffset = max(0,listOffset-24); loadLists() }
                        .disabled(listOffset == 0)
                    Spacer()
                    Button("下一页") { listOffset += 24; loadLists() }
                        .disabled(lists.count <= 24 || listOffset+24 > 100000)
                }.buttonStyle(.borderless)
            }
            if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
        }.navigationTitle("资料详情").navigationBarTitleDisplayMode(.inline)
            .task { reload() }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action(); message = "已保存" }
        catch CatalogError.conflict { message = "资料已变化，请重新读取后编辑。" }
        catch { message = "操作失败，未确认保存。" }
    }
    private func reload() {
        do {
            let state = try model.catalog().state(for: record)
            favorite = state.favorite; status = state.status
            note = state.note; original = state.note
            let info = try model.catalog().referenceInfo(for:record)
            originalInfo = info; category = info.category; summary = info.summary
            ready = true; message = ""
            loadLists()
        } catch { ready = false; message = "无法读取资料" }
    }
    private func loadLists() {
        do { lists = try model.catalog().lists(limit:25,offset:listOffset) }
        catch { lists = []; message = "无法读取清单" }
    }
}

@MainActor
struct PersonalLibraryView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var favorites: [LocalRecord] = []
    @State private var lists: [LocalList] = []
    @State private var favoriteOffset = 0
    @State private var listOffset = 0
    @State private var name = ""
    @State private var editing: LocalList?
    @State private var deleting: LocalList?
    @State private var updatedName = ""
    @State private var message = ""

    var body: some View {
        NavigationStack {
            List {
                Section("我的收藏") {
                    if favorites.isEmpty { Text("暂无收藏").foregroundStyle(.secondary) }
                    ForEach(favorites.prefix(24)) { record in
                        NavigationLink(record.title) { PersonalRecordView(model:model,record:record) }
                    }
                    HStack {
                        Button("上一页") { favoriteOffset = max(0,favoriteOffset-24); reload() }
                            .disabled(favoriteOffset == 0)
                        Spacer()
                        Button("下一页") { favoriteOffset += 24; reload() }
                            .disabled(favorites.count <= 24 || favoriteOffset+24 > 100000)
                    }.buttonStyle(.borderless)
                }
                Section("个人清单") {
                    TextField("新清单名称",text:$name)
                    Button("创建清单") {
                        do {
                            _ = try model.catalog().createList(name:name)
                            name = ""; listOffset = 0; reload()
                        } catch { message = "创建失败" }
                    }.disabled(!model.ready || name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    ForEach(lists.prefix(24)) { item in
                        NavigationLink(item.name) { ListMembersView(model:model,list:item) }
                            .contextMenu {
                                Button("重命名") { updatedName = item.name; editing = item }
                                Button("删除清单", role: .destructive) { deleting = item }
                            }
                    }
                    HStack {
                        Button("上一页") { listOffset = max(0,listOffset-24); reload() }
                            .disabled(listOffset == 0)
                        Spacer()
                        Button("下一页") { listOffset += 24; reload() }
                            .disabled(lists.count <= 24 || listOffset+24 > 100000)
                    }.buttonStyle(.borderless)
                }
                if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
            }.navigationTitle("个人资料")
                .onAppear { model.open(); reload() }
                .refreshable { reload() }
                .alert("重命名清单", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }), presenting: editing) { item in
                    TextField("清单名称", text: $updatedName)
                    Button("保存") {
                        do { try model.catalog().renameList(item, name: updatedName); listOffset = 0; reload() }
                        catch { message = "改名失败，请重新读取清单。" }
                        editing = nil
                    }
                    Button("取消", role: .cancel) { editing = nil }
                }
                .alert("删除此清单？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { item in
                    Button("删除清单", role: .destructive) {
                        do { try model.catalog().deleteList(item); listOffset = 0; reload() }
                        catch { message = "删除失败，请重新读取清单。" }
                        deleting = nil
                    }
                    Button("取消", role: .cancel) { deleting = nil }
                } message: { _ in Text("仅删除清单及其成员关联，不删除原始资料。") }
        }
    }
    private func reload() {
        do {
            let catalog = try model.catalog()
            favorites = try catalog.favorites(limit:25,offset:favoriteOffset)
            if favorites.isEmpty && favoriteOffset > 0 {
                favoriteOffset = 0; favorites = try catalog.favorites(limit:25)
            }
            lists = try catalog.lists(limit:25,offset:listOffset)
            message = ""
        } catch { favorites = []; lists = []; message = "无法读取个人资料" }
    }
}

@MainActor
private struct ListMembersView: View {
    @ObservedObject var model: WorkspaceModel
    let list: LocalList
    @State private var rows: [LocalRecord] = []
    @State private var offset = 0
    @State private var message = ""
    @State private var removing: LocalRecord?

    var body: some View {
        List {
            if rows.isEmpty { Text("暂无资料").foregroundStyle(.secondary) }
            ForEach(rows.prefix(24)) { record in
                NavigationLink(record.title) { PersonalRecordView(model:model,record:record) }
                    .swipeActions {
                        Button("移出", role:.destructive) { removing = record }
                    }
            }
            HStack {
                Button("上一页") { offset = max(0,offset-24); reload() }.disabled(offset == 0)
                Spacer()
                Button("下一页") { offset += 24; reload() }.disabled(rows.count <= 24 || offset+24 > 100000)
            }.buttonStyle(.borderless)
            if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
        }.navigationTitle(list.name)
            .onAppear(perform:reload)
            .refreshable { reload() }
            .alert("从清单移出？", isPresented:Binding(get:{ removing != nil },set:{ if !$0 { removing = nil } })) {
                Button("移出",role:.destructive) {
                    if let record = removing {
                        do { try model.catalog().removeFromList(record,list:list); reload() }
                        catch { message = "移出失败" }
                    }
                    removing = nil
                }
                Button("取消",role:.cancel) { removing = nil }
            } message: { Text("不会删除原始资料。") }
    }
    private func reload() {
        do {
            let catalog = try model.catalog()
            rows = try catalog.members(of: list, limit: 25, offset: offset)
            if rows.isEmpty && offset > 0 {
                offset = 0
                rows = try catalog.members(of: list, limit: 25, offset: 0)
            }
            message = ""
        } catch {
            rows = []
            message = "无法读取清单成员"
        }
    }
}
