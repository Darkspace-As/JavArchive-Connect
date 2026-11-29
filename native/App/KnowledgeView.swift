import SwiftUI
import Foundation
import UniformTypeIdentifiers
import ArchiveCore

private struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data,.json,.commaSeparatedText,.plainText,.pdf] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CatalogError.invalidImport }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:data) }
}

@MainActor
struct KnowledgeView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var rows: [LocalRecord] = []
    @State private var chosen: [LocalRecord] = []
    @State private var offset = 0
    @State private var libraryQuery = ""
    @State private var appliedLibraryQuery = ""
    @State private var format = ExportFormat.md
    @State private var document: ExportDocument?
    @State private var exporting = false
    @State private var exportName = "catalog.md"
    @State private var exportType = UTType.plainText
    @State private var shareURL: URL?
    @State private var inputToken = ""
    @State private var connected = false
    @State private var query = ""
    @State private var pages: [AuthorizedPage] = []
    @State private var cursor: String?
    @State private var parent: AuthorizedPage?
    @State private var draft: NotionConnection.Draft?
    @State private var confirm = false
    @State private var receipts: [ProtectedWorkspace.Receipt] = []
    @State private var busy = false
    @State private var message = ""

    var body: some View {
        NavigationStack {
            List {
                Section("选择本地普通资料") {
                    Text("已选择 \(chosen.count) 条（最多 25 条）")
                    TextField("搜索要导出的资料",text:$libraryQuery).submitLabel(.search)
                        .onSubmit { appliedLibraryQuery = libraryQuery; offset = 0; reload() }
                    Button("筛选资料") { appliedLibraryQuery = libraryQuery; offset = 0; reload() }
                        .disabled(busy)
                    ForEach(rows.prefix(24)) { record in
                        Button {
                            draft = nil
                            if let i = chosen.firstIndex(where:{$0.id == record.id}) { chosen.remove(at:i) }
                            else if chosen.count < 25 { chosen.append(record) }
                        } label: {
                            HStack {
                                Text(record.title)
                                Spacer()
                                Image(systemName:chosen.contains(where:{$0.id == record.id}) ? "checkmark.circle.fill":"circle")
                            }
                        }.disabled(busy)
                    }
                    HStack {
                        Button("上一页") { offset = max(0,offset-24); reload() }.disabled(offset == 0)
                        Spacer()
                        Button("下一页") { offset += 24; reload() }.disabled(rows.count <= 24 || offset+24 > 100000)
                    }.buttonStyle(.borderless)
                    Button("清除选择") { chosen = []; draft = nil }.disabled(busy)
                }
                Section("Obsidian · 本地文件") {
                    Picker("格式", selection:$format) {
                        ForEach(ExportFormat.allCases) { Text($0.rawValue.uppercased()).tag($0) }
                    }
                    Button("导出到文件") {
                        do {
                            document = ExportDocument(data:try LocalExport.render(chosen,format:format))
                            exportName = "catalog."+format.rawValue
                            switch format {
                            case .json: exportType = .json
                            case .csv: exportType = .commaSeparatedText
                            case .pdf: exportType = .pdf
                            case .md: exportType = .plainText
                            }
                            exporting = true
                        } catch { message = "无法生成文件" }
                    }.disabled(chosen.isEmpty)
                    Button("准备分享文件") { prepareShare() }.disabled(chosen.isEmpty)
                    if let shareURL {
                        ShareLink(item:shareURL)
                        Button("清除临时分享文件",role:.destructive) { clearShare() }
                    }
                    Text("由系统文件选择器保存到可访问的目录；不会登录 Obsidian。").font(.caption)
                }
                Section("Notion · 授权连接") {
                    Text(connected ? "已保存本机连接令牌（尚未验证远端）":"尚未配置")
                    SecureField("官方连接 API 令牌",text:$inputToken)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().disabled(busy)
                    Button("保存到 Keychain") {
                        do {
                            try ConnectionVault.save(inputToken)
                            inputToken = ""; connected = true; resetPages()
                            message = "已保存本机授权令牌"
                        } catch { message = "令牌保存失败" }
                    }.disabled(inputToken.isEmpty || busy)
                    Button("解除本机连接",role:.destructive) {
                        do { try ConnectionVault.remove(); connected = false; inputToken = ""; resetPages() }
                        catch { message = "解除失败" }
                    }.disabled(!connected || busy)
                    Text("目前需要手动创建并授权官方连接；不输入账号密码，不是浏览器 OAuth 登录。").font(.caption)
                    TextField("目标页面标题",text:$query)
                        .onChange(of:query) { _,_ in resetPages() }.disabled(busy)
                    Button("查询授权页面") { search(more:false) }.disabled(!connected || busy)
                    ForEach(pages) { page in
                        Button {
                            parent = page; draft = nil
                        } label: {
                            HStack { Text(page.title); Spacer(); if parent == page { Image(systemName:"checkmark") } }
                        }.disabled(busy)
                    }
                    Button("下一批页面") { search(more:true) }.disabled(cursor == nil || busy)
                    Button("预览同步") {
                        do {
                            guard let parent else { return }
                            draft = try NotionConnection.Draft(parent:parent,records:chosen)
                            confirm = true
                        } catch { message = "预览失败" }
                    }.disabled(parent == nil || chosen.isEmpty || busy || !connected)
                    Text("仅新增页面。相同批次在本机留下回执，不自动重试。私人笔记、收藏和凭证不会导出。").font(.caption)
                }
                Section("本机同步回执（最近 100 条）") {
                    Button("刷新回执", action: loadReceipts).disabled(busy)
                    ForEach(receipts) { receipt in
                        VStack(alignment: .leading) {
                            Text(receipt.status == "created" ? "已确认创建" : "待核对 · 不自动重发")
                            Text(receipt.pageID ?? String(receipt.id.prefix(16))).font(.caption).textSelection(.enabled)
                        }
                    }
                }
                if busy { ProgressView() }
                if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
            }
            .navigationTitle("知识库")
            .onDisappear { inputToken = "" }
            .onAppear {
                model.open(); reload(); loadReceipts()
                do { connected = try ConnectionVault.read() != nil }
                catch { message = "暂时无法读取凭证库" }
            }
            .fileExporter(isPresented:$exporting,document:document,contentType:exportType,defaultFilename:exportName) { result in
                document = nil
                switch result {
                case .success: message = "系统报告文件已保存"
                case .failure: message = "文件未保存"
                }
            }
            .alert("确认同步到 Notion？",isPresented:$confirm,presenting:draft) { preview in
                Button("同步 \(preview.records.count) 条") { send(preview) }
                Button("取消",role:.cancel) { draft = nil }
            } message: { preview in
                Text("目标："+preview.parent.title+"\n将新建页面，仅含所选资料标题、来源和编号。")
            }
        }
    }

    private func loadReceipts() {
        do { receipts = try ProtectedWorkspace.receipts() }
        catch { receipts = []; message = "无法读取本机回执" }
    }
    private func reload() {
        do { rows = try model.browse(appliedLibraryQuery,offset:offset) }
        catch { rows = []; message = "无法读取本地资料" }
    }
    private func resetPages() { pages = []; cursor = nil; parent = nil; draft = nil }
    private func client() throws -> NotionConnection {
        guard let token = try ConnectionVault.read() else { throw ConnectionError.invalidCredential }
        return try NotionConnection(token:token)
    }
    private func search(more:Bool) {
        guard !busy else { return }
        if !more { resetPages() }
        let currentCursor = cursor
        let term = query
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await client().search(query:term,cursor:currentCursor)
                pages = result.pages; cursor = result.nextCursor; parent = nil; draft = nil
                message = pages.isEmpty ? "未找到授权页面":"请选择目标页面"
            } catch { message = "查询失败，请检查连接权限和网络" }
        }
    }
    private func send(_ preview:NotionConnection.Draft) {
        guard !busy else { return }
        draft = nil; busy = true
        Task {
            defer { busy = false }
            do {
                let connection = try client()
                let receipt = try ProtectedWorkspace.claim(preview.digest)
                let page = try await connection.send(preview)
                try ProtectedWorkspace.finish(receipt,page:page)
                loadReceipts()
                message = "同步成功 · "+page.uuidString
            } catch {
                loadReceipts()
                message = "未确认同步结果或批次已有回执；请先人工核对 Notion，系统不会自动重发。"
            }
        }
    }
    private func prepareShare() {
        clearShare()
        guard shareURL == nil else { return }
        do {
            let dir = try ProtectedWorkspace.directory().appendingPathComponent("share-"+UUID().uuidString,isDirectory:true)
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.protectionKey:FileProtectionType.complete])
            let file = dir.appendingPathComponent("catalog."+format.rawValue)
            try LocalExport.render(chosen,format:format).write(to:file,options:[.withoutOverwriting,.completeFileProtection])
            shareURL = file
        } catch { message = "无法生成分享文件" }
    }
    private func clearShare() {
        guard let shareURL else { return }
        do { try FileManager.default.removeItem(at:shareURL.deletingLastPathComponent()); self.shareURL = nil }
        catch { message = "临时文件清理失败" }
    }
}
