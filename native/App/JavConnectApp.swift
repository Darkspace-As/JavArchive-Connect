import SwiftUI
import Foundation
import ArchiveCore

@main
struct JavConnectApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
    }
}

@MainActor
final class WorkspaceModel: ObservableObject {
    @Published private(set) var count = 0
    @Published private(set) var state = "正在打开本地数据库"
    @Published private(set) var ready = false
    private var store: LocalCatalog?

    func open() {
        guard store == nil else { return }
        do {
            let directory = try ProtectedWorkspace.directory()
            let catalog = try LocalCatalog(file: directory.appendingPathComponent("native.sqlite"))
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: directory.appendingPathComponent("native.sqlite").path)
            count = try catalog.count()
            store = catalog
            ready = true
            state = "本地数据库可用"
        } catch {
            ready = false
            state = "无法打开本地数据库，请检查设备存储"
        }
    }

    func catalog() throws -> LocalCatalog {
        guard let store else { throw CatalogError.storageUnavailable }
        return store
    }

    func browse(_ query: String, offset: Int, category: ReferenceCategory? = nil,
                favoriteOnly: Bool = false, status: RecordStatus? = nil,
                order: ReferenceOrder = .title) throws -> [LocalRecord] {
        guard let store else { throw CatalogError.storageUnavailable }
        return try store.records(query:query,limit:25,offset:offset,category:category,favoriteOnly:favoriteOnly,status:status,order:order)
    }

    func addReference(_ record: LocalRecord, info: ReferenceInfo) throws -> Bool {
        let inserted = try catalog().addReference(record,info:info)
        count = try catalog().count()
        return inserted
    }

    func restoreBackup(_ backup: PrivateLibraryBackup) throws {
        try catalog().restorePrivateBackup(backup)
        count = try catalog().count()
    }

    func importRecords(_ records: [LocalRecord]) throws -> Int {
        guard let store else { throw CatalogError.storageUnavailable }
        let inserted = try store.addBatch(records)
        count = try store.count()
        return inserted
    }

    func addExample() {
        guard let store else { return }
        do {
            let sample = try LocalRecord(source: "fixture", externalID: "MUSEUM-001", title: "博物馆归档示例")
            let added = try store.add(sample)
            count = try store.count()
            state = added ? "已保存一条合成示例" : "示例已存在，未覆盖"
        } catch {
            state = "保存失败"
        }
    }
}

@MainActor
struct RootView: View {
    @StateObject private var model = WorkspaceModel()
    @Environment(\.scenePhase) private var phase
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("privacyCover") private var privacyCover = true
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            Group {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--ui-test-offline") {
                    PreviewHomeView(model:model,selection:$selection)
                } else {
                    OnlineHomeView(workspace:model,selection:$selection)
                }
                #else
                OnlineHomeView(workspace:model,selection:$selection)
                #endif
            }
                .tabItem { Label("首页", systemImage: "house") }.tag(0)
            NativeLibraryView(model: model)
                .tabItem { Label("资料", systemImage: "doc.text.magnifyingglass") }.tag(1)
            PersonalLibraryView(model: model)
                .tabItem { Label("个人", systemImage: "heart") }.tag(2)
            KnowledgeView(model: model)
                .tabItem { Label("知识库", systemImage: "square.and.arrow.up") }.tag(3)
            NavigationStack {
                List {
                    Section("应用") {
                        LabeledContent("版本", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.32.0")
                        LabeledContent("存储", value: "独立本地 SQLite")
                    }
                    Section("外观") {
                        NavigationLink { AppIconPickerView() } label: { Label("应用图标", systemImage: "app.badge") }.accessibilityIdentifier("settings.icons")

                        Picker("外观", selection: $appearance) {
                            Text("跟随系统").tag("system")
                            Text("浅色").tag("light")
                            Text("深色").tag("dark")
                        }
                    }
                    Section("隐私") {
                        Toggle("离开应用时遮挡内容", isOn: $privacyCover)
                        Text("仅为界面遮挡，不是身份验证，也不能保证系统截图被阻止。").font(.caption)
                    }
                    Section("授权与数据") {
                        NavigationLink { PrivateBackupView(model:model) } label: { Label("备份与恢复",systemImage:"externaldrive") }
                        NavigationLink { ConnectionStatusView() } label: { Label("授权连接",systemImage:"person.crop.circle") }
                        Button { selection = 1 } label: { Label("导入或新增资料",systemImage:"folder") }
                        Button { selection = 3 } label: { Label("文件导出与知识库",systemImage:"square.and.arrow.up") }
                    }
                    Section("当前能力") {
                        Text("本机单用户模式；知识库页支持本地文件交付及手动授权的 Notion 连接令牌。OAuth 浏览器登录尚未实现。")
                        Text("本机数据库独立；可明确选择紧凑 JSON 文件导入普通资料，不支持跨端自动同步。")
                    }
                }.navigationTitle("设置")
            }.tabItem { Label("设置", systemImage: "gearshape") }.tag(4)
        }
        .tint(Color.accentColor)
        .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
        .overlay {
            if privacyCover && phase != .active {
                ZStack {
                    Color(uiColor: .systemBackground).ignoresSafeArea()
                    Label("JavConnect", systemImage: "lock.shield").font(.title2)
                }.accessibilityHidden(true)
            }
        }
        .task { model.open() }
    }
}
