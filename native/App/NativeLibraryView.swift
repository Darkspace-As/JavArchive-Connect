import SwiftUI
import Foundation
import UniformTypeIdentifiers
import ArchiveCore

@MainActor
struct NativeLibraryView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var query = ""
    @State private var appliedQuery = ""
    @State private var offset = 0
    @State private var rows: [LocalRecord] = []
    @State private var more = false
    @State private var message = ""
    @State private var choosingFile = false
    @State private var pending: [LocalRecord] = []
    @State private var previewOpen = false
    @State private var adding = false
    @State private var category: ReferenceCategory?
    @State private var status: RecordStatus?
    @State private var favoriteOnly = false
    @State private var order = ReferenceOrder.title
    @AppStorage("libraryGrid") private var grid = true
    @State private var recent: [String] = []
    @State private var info: [LocalRecord.Identity: ReferenceInfo] = [:]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    HStack {
                        TextField("资料名称或编号",text:$query)
                            .submitLabel(.search).onSubmit { search() }
                            .padding(10).background(.thinMaterial,in:RoundedRectangle(cornerRadius:10))
                        Button("搜索",action:search).buttonStyle(.borderedProminent)
                    }
                    if !recent.isEmpty {
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack {
                                Text("本次查询").font(.caption).foregroundStyle(.secondary)
                                ForEach(recent,id:\.self) { term in
                                    Button(term) { query = term; search() }.font(.caption).buttonStyle(.bordered)
                                }
                                Button("清除") { recent = [] }.font(.caption)
                            }
                        }
                    }
                    ScrollView(.horizontal,showsIndicators:false) {
                        HStack(spacing:8) {
                            categoryButton(nil)
                            ForEach(ReferenceCategory.allCases) { categoryButton($0) }
                        }
                    }
                    HStack {
                        Menu {
                            Toggle("仅收藏",isOn:$favoriteOnly)
                            Picker("状态",selection:$status) {
                                Text("全部状态").tag(nil as RecordStatus?)
                                Text("计划").tag(Optional(RecordStatus.planned))
                                Text("进行中").tag(Optional(RecordStatus.inProgress))
                                Text("完成").tag(Optional(RecordStatus.completed))
                                Text("归档").tag(Optional(RecordStatus.archived))
                            }
                            Picker("排序",selection:$order) {
                                Text("按标题").tag(ReferenceOrder.title)
                                Text("按来源和编号").tag(ReferenceOrder.identity)
                            }
                        } label: { Label("筛选",systemImage:"line.3.horizontal.decrease.circle") }
                        Spacer()
                        Button { grid.toggle() } label: {
                            Image(systemName:grid ? "list.bullet" : "square.grid.2x2")
                        }.accessibilityLabel(grid ? "切换列表" : "切换网格")
                        Button("重置") {
                            query = ""; category = nil; status = nil; favoriteOnly = false; order = .title
                            search()
                        }
                    }
                    HStack {
                        Button("新增",systemImage:"plus") { adding = true }.accessibilityIdentifier("reference.add")
                        Spacer()
                        Button("导入 JSON",systemImage:"square.and.arrow.down") { choosingFile = true }
                    }.buttonStyle(.bordered).disabled(!model.ready)
                    if rows.isEmpty {
                        ContentUnavailableView {
                            Label("暂无匹配资料",systemImage:"folder")
                        } description: {
                            Text(message.isEmpty ? "可新增普通资料或导入本地文件。" : message)
                        }
                    } else {
                        if grid {
                            LazyVGrid(columns:[GridItem(.adaptive(minimum:100),spacing:12)],spacing:16) {
                                ForEach(rows) { record in
                                    NavigationLink {
                                        PersonalRecordView(model:model,record:record)
                                    } label: {
                                        VStack(alignment:.leading,spacing:6) {
                                            ReferenceCover(title:record.title,category:info[record.id]?.category ?? .other)
                                            Text(record.title).font(.subheadline.weight(.medium)).lineLimit(2)
                                            Text(record.externalID).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                        }.frame(maxWidth:.infinity,alignment:.leading)
                                    }.buttonStyle(.plain)
                                }
                            }
                        } else {
                            ForEach(rows) { record in
                                NavigationLink {
                                    PersonalRecordView(model:model,record:record)
                                } label: {
                                    HStack(alignment:.top,spacing:12) {
                                        ReferenceCover(title:record.title,category:info[record.id]?.category ?? .other).frame(width:70)
                                        VStack(alignment:.leading,spacing:6) {
                                            Text(record.title).font(.headline).lineLimit(2)
                                            Text(record.source+" / "+record.externalID).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                            if let summary = info[record.id]?.summary, !summary.isEmpty {
                                                Text(summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                            }
                                        }
                                        Spacer()
                                        Image(systemName:"chevron.right").foregroundStyle(.secondary)
                                    }.padding(.vertical,4)
                                }.buttonStyle(.plain)
                            }
                        }
                        HStack {
                            Button("上一页") { offset = max(0,offset-24); reload() }.disabled(offset == 0)
                            Spacer()
                            Text("第 \(offset/24+1) 页").font(.caption)
                            Spacer()
                            Button("下一页") { offset += 24; reload() }.disabled(!more)
                        }.buttonStyle(.bordered)
                    }
                    if !message.isEmpty && !rows.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
                }.padding(16).frame(maxWidth:900).frame(maxWidth:.infinity)
            }
            .navigationTitle("资料库")
            .onAppear { model.open(); reload() }
            .onChange(of:category) { _,_ in offset = 0; reload() }
            .onChange(of:status) { _,_ in offset = 0; reload() }
            .onChange(of:favoriteOnly) { _,_ in offset = 0; reload() }
            .onChange(of:order) { _,_ in offset = 0; reload() }
            .sheet(isPresented:$adding) { AddReferenceView(model:model) { query = ""; appliedQuery = ""; category = nil; status = nil; favoriteOnly = false; offset = 0; reload() } }
            .refreshable { reload() }
            .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                    guard info.isRegularFile == true, info.isSymbolicLink != true,
                          let size = info.fileSize, (1...CompactImport.maxBytes).contains(size) else {
                        throw CatalogError.invalidImport
                    }
                    let handle = try FileHandle(forReadingFrom: url)
                    defer { try? handle.close() }
                    let data = try handle.read(upToCount: CompactImport.maxBytes + 1) ?? Data()
                    pending = try CompactImport.parse(data)
                    previewOpen = true
                } catch {
                    pending = []
                    message = "未导入：请选择符合紧凑格式的本地 JSON 文件。"
                }
            }
            .sheet(isPresented: $previewOpen, onDismiss: { pending = [] }) {
                NavigationStack {
                    List {
                        Section {
                            Text("共 \(pending.count) 条资料。此时尚未写入数据库；已有相同来源和编号的资料不会被覆盖。仅导入你有权处理的普通资料。")
                        }
                        ForEach(pending) { record in
                            VStack(alignment: .leading) {
                                Text(record.title)
                                Text(record.source + " / " + record.externalID)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .navigationTitle("导入预览")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { previewOpen = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("确认保存") {
                                do {
                                    let count = try model.importRecords(pending)
                                    let skipped = pending.count - count
                                    query = ""; appliedQuery = ""; offset = 0
                                    reload()
                                    message = "新增 \(count) 条，跳过重复 \(skipped) 条"
                                } catch { message = "导入失败" }
                                previewOpen = false
                            }.disabled(pending.isEmpty)
                        }
                    }
                }
            }
        }
    }

    private func categoryButton(_ value:ReferenceCategory?) -> some View {
        Button { category = value } label: {
            Text(value?.label ?? "全部").font(.subheadline)
                .padding(.horizontal,14).padding(.vertical,8)
                .background(category == value ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.08),in:Capsule())
        }.buttonStyle(.plain)
    }

    private func search() {
        appliedQuery = query.trimmingCharacters(in:.whitespacesAndNewlines)
        if !appliedQuery.isEmpty && appliedQuery.unicodeScalars.count <= 200 {
            recent.removeAll { $0 == appliedQuery }; recent.insert(appliedQuery,at:0); recent = Array(recent.prefix(5))
        }
        offset = 0
        reload()
    }

    private func reload() {
        do {
            var result = try model.browse(appliedQuery,offset:offset,category:category,favoriteOnly:favoriteOnly,status:status,order:order)
            if result.isEmpty && offset > 0 {
                offset = 0
                result = try model.browse(appliedQuery,offset:0,category:category,favoriteOnly:favoriteOnly,status:status,order:order)
            }
            more = result.count > 24 && offset + 24 <= 100000
            rows = Array(result.prefix(24))
            let catalog = try model.catalog()
            info = Dictionary(uniqueKeysWithValues:try rows.map { ($0.id,try catalog.referenceInfo(for:$0)) })
            message = rows.isEmpty ? "未找到匹配资料" : ""
        } catch {
            rows = []; info = [:]; more = false
            message = "查询失败，请检查数据库或关键词长度。"
        }
    }
}

