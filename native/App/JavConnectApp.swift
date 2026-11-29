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
    let onlineCatalog = OnlineCatalogRepository()
    let browsingHistory = CatalogBrowsingHistoryStore()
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

    func addOnlineReference(_ item: OnlineCatalogItem) throws -> Bool {
        let mapped = try OnlineCatalogLocalReference(item: item)
        return try addReference(mapped.record, info: mapped.info)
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
            GuestHomeView(repository: model.onlineCatalog, workspace: model,
                          historyStore: model.browsingHistory, selection: $selection)
                .tabItem { Label("首页", systemImage: "house") }.tag(0)
            LocalWorkspaceHome(model: model)
                .tabItem { Label("本地", systemImage: "folder") }.tag(1)
            HierarchicalSettings(model: model, appearance: $appearance, privacyCover: $privacyCover)
                .tabItem { Label("设置", systemImage: "gearshape") }.tag(2)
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
