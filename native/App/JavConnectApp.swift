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

    func browse(_ query: String, offset: Int) throws -> [LocalRecord] {
        guard let store else { throw CatalogError.storageUnavailable }
        return try store.records(query: query, limit: 25, offset: offset)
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
    @State private var confirmExample = false
    @Environment(\.scenePhase) private var phase
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("privacyCover") private var privacyCover = true
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("本地资料工作台")
                            .font(.largeTitle.bold())
                        Text("独立原生应用 · 无需外部账号")
                            .foregroundStyle(.secondary)
                        GroupBox {
                            VStack(alignment: .leading, spacing: 12) {
                                Label("本机收录数量", systemImage: "internaldrive")
                                if model.ready {
                                    Text("\(model.count)").font(.system(.largeTitle, design: .rounded).bold())
                                }
                                Text(model.state).font(.subheadline).foregroundStyle(.secondary)
                                if !model.ready {
                                    Button("重新打开数据库", action: model.open)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                        GroupBox("快捷入口") {
                            VStack(alignment: .leading, spacing: 16) {
                                Button("浏览资料", systemImage: "magnifyingglass") { selection = 1 }
                                Button("个人清单", systemImage: "heart") { selection = 2 }
                                Button("文件与知识库", systemImage: "square.and.arrow.up") { selection = 3 }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                        GroupBox("开发示例") {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("只有明确确认后才保存一条合成的普通资料；不会连接网络或覆盖已有资料。")
                                    .font(.subheadline)
                                Button("添加本地示例") { confirmExample = true }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(!model.ready)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }.padding()
                    .frame(maxWidth: 740)
                    .frame(maxWidth: .infinity)
                }
                .navigationTitle("JavConnect")
                .confirmationDialog("保存合成示例？", isPresented: $confirmExample, titleVisibility: .visible) {
                    Button("保存示例", action: model.addExample)
                    Button("取消", role: .cancel) {}
                }
            }.tabItem { Label("首页", systemImage: "house") }.tag(0)
            NativeLibraryView(model: model)
                .tabItem { Label("资料", systemImage: "doc.text.magnifyingglass") }.tag(1)
            PersonalLibraryView(model: model)
                .tabItem { Label("个人", systemImage: "heart") }.tag(2)
            KnowledgeView(model: model)
                .tabItem { Label("知识库", systemImage: "square.and.arrow.up") }.tag(3)
            NavigationStack {
                List {
                    Section("应用") {
                        LabeledContent("版本", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.13.0")
                        LabeledContent("存储", value: "独立本地 SQLite")
                    }
                    Section("显示与隐私") {
                        Picker("外观", selection: $appearance) {
                            Text("跟随系统").tag("system")
                            Text("浅色").tag("light")
                            Text("深色").tag("dark")
                        }
                        Toggle("离开应用时遮挡内容", isOn: $privacyCover)
                        Text("仅为界面遮挡，不是身份验证，也不能保证系统截图被阻止。").font(.caption)
                    }
                    Section("当前能力") {
                        Text("本机单用户模式；知识库页支持本地文件交付及手动授权的 Notion 连接令牌。OAuth 浏览器登录尚未实现。")
                        Text("本机数据库独立；可明确选择紧凑 JSON 文件导入普通资料，不支持跨端自动同步。")
                    }
                }.navigationTitle("设置")
            }.tabItem { Label("设置", systemImage: "gearshape") }.tag(4)
        }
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
