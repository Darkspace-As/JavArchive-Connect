import SwiftUI
import Foundation
import UniformTypeIdentifiers
import ArchiveCore

private struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CatalogError.invalidImport }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:data) }
}
@MainActor
struct PrivateBackupView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var document: BackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var exportConfirm = false
    @State private var restoreConfirm = false
    @State private var pending: PrivateLibraryBackup?
    @State private var message = ""

    var body: some View {
        List {
            Section("私人资料备份") {
                Text("包含本机普通资料、简介、私人笔记、收藏、状态及清单关系，不包含凭证或同步回执。")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("导出私人备份",systemImage:"square.and.arrow.up") { exportConfirm = true }
                    .disabled(!model.ready)
                Button("选择备份并预览",systemImage:"square.and.arrow.down") { importing = true }
                    .disabled(!model.ready)
            }
            Section("注意") {
                Text("备份为未加密 JSON，请保存在可信私人目录。仅允许恢复到空资料库，不会覆盖已有资料；清单将获得新的本地编号。")
                Text("上限：500 条资料、100 个清单、8 MiB；超过上限时拒绝操作，不截断数据。")
            }.font(.footnote)
            if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
        }.navigationTitle("备份与恢复")
        .task { model.open() }
        .confirmationDialog("导出未加密私人备份？",isPresented:$exportConfirm,titleVisibility:.visible) {
            Button("确认导出") {
                do {
                    document = BackupDocument(try model.catalog().privateBackup().encoded())
                    exporting = true
                } catch { message = "无法创建完整备份，请检查数据库及大小限制。" }
            }
            Button("取消",role:.cancel) {}
        }
        .fileExporter(isPresented:$exporting,document:document,contentType:.json,defaultFilename:"JavConnect-private-backup.json") { result in
            document = nil
            switch result {
            case .success: message = "系统已确认导出"
            case .failure: message = "导出未成功"
            }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let info = try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
                guard info.isRegularFile == true, info.isSymbolicLink != true,
                    let size = info.fileSize,(1...PrivateLibraryBackup.maxBytes).contains(size) else { throw CatalogError.invalidImport }
                let handle = try FileHandle(forReadingFrom:url)
                defer { try? handle.close() }
                pending = try PrivateLibraryBackup.parse(handle.read(upToCount:PrivateLibraryBackup.maxBytes+1) ?? Data())
                restoreConfirm = true
            } catch { pending = nil; message = "备份无效、无法读取或超过大小限制。" }
        }
        .alert("确认恢复到空资料库？",isPresented:$restoreConfirm,presenting:pending) { backup in
            Button("确认恢复") {
                do { try model.restoreBackup(backup); message = "恢复成功" }
                catch { message = "恢复未成功；仅支持空资料库，失败不会覆盖已有资料。" }
                pending = nil
            }
            Button("取消",role:.cancel) { pending = nil }
        } message: { backup in
            Text("已验证备份：\(backup.recordCount) 条资料，\(backup.listCount) 个清单。尚未写入数据库。")
        }
    }
}
