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

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("资料名称或编号", text: $query)
                        .submitLabel(.search)
                        .onSubmit { search() }
                    HStack {
                        Button("搜索", action: search)
                        Spacer()
                        Button("清空") { query = ""; search() }
                    }
                    Button("导入本地 JSON 文件", systemImage: "square.and.arrow.down") {
                        choosingFile = true
                    }
                    .disabled(!model.ready)
                }
                Section {
                    if rows.isEmpty {
                        Text(message.isEmpty ? "暂无资料" : message)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(rows) { record in
                            NavigationLink {
                                PersonalRecordView(model: model, record: record)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(record.title).font(.headline)
                                    Text(record.source + " / " + record.externalID)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        HStack {
                            Button("上一页") { offset = max(0, offset - 24); reload() }
                                .disabled(offset == 0)
                            Spacer()
                            Text("第 \(offset / 24 + 1) 页").font(.caption)
                            Spacer()
                            Button("下一页") { offset += 24; reload() }.disabled(!more)
                        }
                        .buttonStyle(.borderless)
                        if !message.isEmpty { Text(message).font(.caption) }
                    }
                } header: { Text("本地资料") }
            }
            .navigationTitle("资料库")
            .task { model.open(); reload() }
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

    private func search() {
        appliedQuery = query
        offset = 0
        reload()
    }

    private func reload() {
        do {
            var result = try model.browse(appliedQuery, offset: offset)
            if result.isEmpty && offset > 0 {
                offset = 0
                result = try model.browse(appliedQuery, offset: 0)
            }
            more = result.count > 24 && offset + 24 <= 100000
            rows = Array(result.prefix(24))
            message = rows.isEmpty ? "未找到匹配资料" : ""
        } catch {
            rows = []; more = false
            message = "查询失败，请检查数据库或关键词长度。"
        }
    }
}

private struct RecordDetail: View {
    let record: LocalRecord

    var body: some View {
        List {
            Section("资料信息") {
                Text(record.title).font(.headline)
                LabeledContent("来源", value: record.source)
                LabeledContent("编号", value: record.externalID)
            }
            Section("存储") { Text("仅本地记录，不连接外部服务。") }
        }
        .navigationTitle("资料详情")
        .navigationBarTitleDisplayMode(.inline)
    }
}
