import SwiftUI
import ArchiveCore

@MainActor
private final class FootprintsModel: ObservableObject {
    @Published private(set) var entries: [CatalogBrowsingHistoryEntry] = []
    @Published private(set) var enabled = false
    @Published private(set) var loadError: String?

    private let store: CatalogBrowsingHistoryStore

    init(store: CatalogBrowsingHistoryStore) { self.store = store }

    func refresh() async {
        do {
            enabled = await store.isEnabled()
            entries = try await store.entries()
            loadError = nil
        } catch {
            loadError = "无法读取本机足迹。"
        }
    }

    func setEnabled(_ value: Bool) {
        Task {
            await store.setEnabled(value)
            await refresh()
        }
    }

    func clear() {
        Task {
            do {
                try await store.clear()
                await refresh()
            } catch {
                loadError = "清除足迹失败，请稍后重试。"
            }
        }
    }
}

@MainActor
struct FootprintsView: View {
    @StateObject private var model: FootprintsModel
    private let repository: OnlineCatalogRepository
    @ObservedObject private var workspace: WorkspaceModel
    private let historyStore: CatalogBrowsingHistoryStore

    init(repository: OnlineCatalogRepository, workspace: WorkspaceModel,
         historyStore: CatalogBrowsingHistoryStore) {
        self.repository = repository
        self.workspace = workspace
        self.historyStore = historyStore
        self._model = StateObject(wrappedValue: FootprintsModel(store: historyStore))
    }

    var body: some View {
        List {
            Section("隐私控制") {
                Toggle("记录浏览足迹", isOn: Binding(
                    get: { model.enabled },
                    set: { model.setEnabled($0) }
                ))
                .accessibilityIdentifier("home.footprints.toggle")
                Text("足迹默认关闭。只有你开启记录且来源明确允许保留浏览历史时，才写入本机独立文件；不写入私人 SQLite 或备份。关闭后停止新增，已有记录可单独清除。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let loadError = model.loadError {
                Section {
                    Label(loadError, systemImage: "exclamationmark.triangle")
                    Button("清除损坏的足迹文件", role: .destructive, action: model.clear)
                }
            }

            if model.entries.isEmpty {
                Section {
                    ContentUnavailableView(
                        model.enabled ? "还没有浏览足迹" : "浏览足迹已关闭",
                        systemImage: model.enabled ? "clock" : "hand.raised",
                        description: Text(model.enabled
                            ? "仅当当前来源允许记录时，打开在线资料详情才会留下足迹。"
                            : "如需记录，可启用上方开关；不会从本地私人资料生成足迹。")
                    )
                    .accessibilityIdentifier("home.footprints.empty")
                }
            } else {
                Section("最近访问") {
                    ForEach(model.entries) { entry in
                        NavigationLink {
                            OnlineCatalogDetailView(
                                repository: repository,
                                workspace: workspace,
                                identity: entry.identity,
                                historyStore: historyStore
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.title).font(.headline).lineLimit(2)
                                Text(entry.identity.value)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(entry.visitedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 3)
                        }
                        .accessibilityIdentifier("home.footprints.item.\(entry.identity.value)")
                    }
                    Button("清除全部足迹", role: .destructive, action: model.clear)
                        .accessibilityIdentifier("home.footprints.clear")
                }
            }
        }
        .listStyle(.insetGrouped)
        .task { await model.refresh() }
    }
}

private enum ExtensionLoadState<Value> {
    case idle
    case loading
    case loaded(Value)
    case empty
    case unavailable(OnlineCatalogFailure)
    case failed(OnlineCatalogFailure)
}

@MainActor
private final class RankingsModel: ObservableObject {
    @Published private(set) var sources: [CatalogProviderDescriptor] = []
    @Published var selectedSourceID: String?
    @Published private(set) var categories: [CatalogCategory] = []
    @Published var selectedCategoryID: String?
    @Published var period: CatalogRankingPeriod = .weekly
    @Published private(set) var state: ExtensionLoadState<CatalogPage> = .idle

    private let repository: OnlineCatalogRepository
    private var generation = 0
    private var task: Task<Void, Never>?

    init(repository: OnlineCatalogRepository) { self.repository = repository }

    func reload() {
        generation += 1
        let current = generation
        task?.cancel()
        state = .loading
        task = Task { @MainActor in await performLoad(generation: current) }
    }

    func cancel() {
        generation += 1
        task?.cancel()
        task = nil
    }

    private func performLoad(generation: Int) async {
        sources = await repository.availableSources()
        guard generation == self.generation, !Task.isCancelled else { return }
        if let selectedSourceID, !sources.contains(where: { $0.identifier == selectedSourceID }) {
            self.selectedSourceID = nil
        }
        guard sources.count <= 1 || selectedSourceID != nil else {
            categories = []
            state = .unavailable(.sourceSelectionRequired)
            return
        }
        let sourceID = sources.count == 1 ? sources[0].identifier : selectedSourceID
        if let descriptor = sources.first(where: { $0.identifier == sourceID }),
           descriptor.availability(of: .categories) == .availableToGuests,
           descriptor.permissions.networkRequests == .permitted,
           descriptor.permissions.metadataDisplay == .permitted {
            do {
                let response = try await repository.categories(sourceID: sourceID)
                guard generation == self.generation, !Task.isCancelled else { return }
                categories = response.value
                if let selectedCategoryID, !categories.contains(where: { $0.id == selectedCategoryID }) {
                    self.selectedCategoryID = nil
                }
            } catch {
                categories = []
            }
        } else {
            categories = []
        }
        do {
            let request = try CatalogRankingRequest(period: period, categoryID: selectedCategoryID)
            let response = try await repository.rankings(request, sourceID: sourceID)
            guard generation == self.generation, !Task.isCancelled else { return }
            state = response.value.items.isEmpty ? .empty : .loaded(response.value)
        } catch is CancellationError {
            return
        } catch let failure as OnlineCatalogFailure {
            guard generation == self.generation else { return }
            state = failure.isSourceUnavailable ? .unavailable(failure) : .failed(failure)
        } catch {
            guard generation == self.generation else { return }
            state = .failed(.network)
        }
    }
}

@MainActor
struct OnlineRankingsView: View {
    @StateObject private var model: RankingsModel
    private let repository: OnlineCatalogRepository
    @ObservedObject private var workspace: WorkspaceModel
    private let historyStore: CatalogBrowsingHistoryStore
    private let isActive: Bool

    init(repository: OnlineCatalogRepository, workspace: WorkspaceModel,
         historyStore: CatalogBrowsingHistoryStore, isActive: Bool) {
        self.repository = repository
        self.workspace = workspace
        self.historyStore = historyStore
        self.isActive = isActive
        self._model = StateObject(wrappedValue: RankingsModel(repository: repository))
    }

    var body: some View {
        VStack(spacing: 0) {
            rankingControls
            Divider()
            HStack(spacing: 0) {
                categoryRail
                Divider()
                rankingContent
            }
        }
        .task { if isActive { model.reload() } }
        .onChange(of: model.period) { _, _ in model.reload() }
        .onChange(of: model.selectedCategoryID) { _, _ in model.reload() }
        .onChange(of: model.selectedSourceID) { _, _ in model.reload() }
        .onChange(of: isActive) { _, active in
            if active { model.reload() } else { model.cancel() }
        }
        .onDisappear { model.cancel() }
    }

    private var rankingControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("排行榜周期", selection: $model.period) {
                Text("日榜").tag(CatalogRankingPeriod.daily)
                Text("周榜").tag(CatalogRankingPeriod.weekly)
                Text("月榜").tag(CatalogRankingPeriod.monthly)
                Text("季度").tag(CatalogRankingPeriod.quarterly)
                Text("年度").tag(CatalogRankingPeriod.yearly)
                Text("全部").tag(CatalogRankingPeriod.allTime)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("home.rankings.period")

            if model.sources.count > 1 {
                Picker("数据来源", selection: $model.selectedSourceID) {
                    Text("请选择来源").tag(Optional<String>.none)
                    ForEach(model.sources, id: \.identifier) { source in
                        Text(source.displayName).tag(Optional(source.identifier))
                    }
                }
                .accessibilityIdentifier("home.rankings.source")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var categoryRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 5) {
                categoryButton(title: "全部", id: nil)
                ForEach(model.categories) { category in categoryButton(title: category.name, id: category.id) }
            }
            .padding(.vertical, 10)
        }
        .frame(width: 106)
        .accessibilityIdentifier("home.rankings.categories")
    }

    private func categoryButton(title: String, id: String?) -> some View {
        Button {
            model.selectedCategoryID = id
        } label: {
            Text(title)
                .font(.subheadline.weight(model.selectedCategoryID == id ? .semibold : .regular))
                .foregroundStyle(model.selectedCategoryID == id ? Color.accentColor : Color.primary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(model.selectedCategoryID == id ? Color.accentColor.opacity(0.10) : .clear)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var rankingContent: some View {
        Group {
            switch model.state {
            case .idle, .loading:
                ProgressView("正在读取排行榜…")
                    .accessibilityIdentifier("home.rankings.loading")
            case .loaded(let page):
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(page.items.indices, id: \.self) { index in
                            let item = page.items[index]
                            NavigationLink {
                                OnlineCatalogDetailView(repository: repository, workspace: workspace,
                                                       identity: item.identity, historyStore: historyStore,
                                                       initialItem: item)
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Text("\(index + 1)")
                                        .font(.title3.bold())
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 30)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title).font(.headline).lineLimit(2)
                                        Text(item.code ?? item.identity.value)
                                            .font(.caption).foregroundStyle(.secondary)
                                        if let score = item.score {
                                            Label(score, systemImage: "star.fill")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(12)
                                .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                }
            case .empty:
                ContentUnavailableView("暂无排行榜数据", systemImage: "chart.bar",
                                       description: Text("来源返回了空结果；不会以本机评分或合成排行填充。"))
                    .accessibilityIdentifier("home.rankings.empty")
            case .unavailable(let failure):
                unavailablePanel(title: "排行榜暂不可用", failure: failure, identifier: "home.rankings.unavailable")
            case .failed(let failure):
                unavailablePanel(title: "排行榜读取失败", failure: failure, identifier: "home.rankings.error")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func unavailablePanel(title: String, failure: OnlineCatalogFailure, identifier: String) -> some View {
        VStack(spacing: 12) {
            ContentUnavailableView(title, systemImage: "chart.bar.xaxis",
                                   description: Text(failure.errorDescription ?? "当前来源不可用。"))
                .accessibilityIdentifier(identifier)
            Button("重试", action: model.reload).buttonStyle(.bordered)
        }
        .padding(12)
    }
}

@MainActor
private final class HotReviewsModel: ObservableObject {
    @Published private(set) var sources: [CatalogProviderDescriptor] = []
    @Published var selectedSourceID: String?
    @Published var period: CatalogRankingPeriod = .weekly
    @Published private(set) var state: ExtensionLoadState<CatalogHotReviewsPage> = .idle

    private let repository: OnlineCatalogRepository
    private var generation = 0
    private var task: Task<Void, Never>?

    init(repository: OnlineCatalogRepository) { self.repository = repository }

    func reload() {
        generation += 1
        let current = generation
        task?.cancel()
        state = .loading
        task = Task { @MainActor in
            do {
                sources = await repository.availableSources()
                guard current == generation, !Task.isCancelled else { return }
                if let selectedSourceID, !sources.contains(where: { $0.identifier == selectedSourceID }) {
                    self.selectedSourceID = nil
                }
                guard sources.count <= 1 || selectedSourceID != nil else {
                    state = .unavailable(.sourceSelectionRequired)
                    return
                }
                let sourceID = sources.count == 1 ? sources[0].identifier : selectedSourceID
                let request = try CatalogHotReviewsRequest(period: period)
                let response = try await repository.hotReviews(request, sourceID: sourceID)
                guard current == generation, !Task.isCancelled else { return }
                state = response.value.reviews.isEmpty ? .empty : .loaded(response.value)
            } catch is CancellationError {
                return
            } catch let failure as OnlineCatalogFailure {
                guard current == generation else { return }
                state = failure.isSourceUnavailable ? .unavailable(failure) : .failed(failure)
            } catch {
                guard current == generation else { return }
                state = .failed(.network)
            }
        }
    }

    func cancel() {
        generation += 1
        task?.cancel()
        task = nil
    }
}

@MainActor
struct OnlineHotReviewsView: View {
    @StateObject private var model: HotReviewsModel
    private let repository: OnlineCatalogRepository
    @ObservedObject private var workspace: WorkspaceModel
    private let historyStore: CatalogBrowsingHistoryStore
    private let isActive: Bool

    init(repository: OnlineCatalogRepository, workspace: WorkspaceModel,
         historyStore: CatalogBrowsingHistoryStore, isActive: Bool) {
        self.repository = repository
        self.workspace = workspace
        self.historyStore = historyStore
        self.isActive = isActive
        self._model = StateObject(wrappedValue: HotReviewsModel(repository: repository))
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("热评时间范围", selection: $model.period) {
                Text("周度").tag(CatalogRankingPeriod.weekly)
                Text("月度").tag(CatalogRankingPeriod.monthly)
                Text("季度").tag(CatalogRankingPeriod.quarterly)
                Text("年度").tag(CatalogRankingPeriod.yearly)
                Text("全部").tag(CatalogRankingPeriod.allTime)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .accessibilityIdentifier("home.hotReviews.period")

            if model.sources.count > 1 {
                Picker("数据来源", selection: $model.selectedSourceID) {
                    Text("请选择来源").tag(Optional<String>.none)
                    ForEach(model.sources, id: \.identifier) { source in
                        Text(source.displayName).tag(Optional(source.identifier))
                    }
                }
                .padding(.horizontal, 14)
                .accessibilityIdentifier("home.hotReviews.source")
            }

            Group {
                switch model.state {
                case .idle, .loading:
                    ProgressView("正在读取热评…").accessibilityIdentifier("home.hotReviews.loading")
                case .loaded(let page):
                    List(page.reviews) { featured in
                        NavigationLink {
                            OnlineCatalogDetailView(repository: repository, workspace: workspace,
                                                   identity: featured.itemIdentity, historyStore: historyStore)
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(featured.itemTitle).font(.headline).lineLimit(2)
                                Text(featured.review.content).font(.body).lineLimit(4)
                                HStack {
                                    Text(featured.review.author)
                                    if let score = featured.review.score { Text("评分 \(score)") }
                                    if let date = featured.review.publishedAt { Text(date) }
                                }
                                .font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 5)
                        }
                    }
                    .listStyle(.plain)
                case .empty:
                    ContentUnavailableView("暂无热评", systemImage: "text.bubble",
                                           description: Text("当前来源没有返回评论；不会生成或猜测评论内容。"))
                        .accessibilityIdentifier("home.hotReviews.empty")
                case .unavailable(let failure):
                    unavailablePanel(title: "热评暂不可用", failure: failure,
                                     identifier: "home.hotReviews.unavailable")
                case .failed(let failure):
                    unavailablePanel(title: "热评读取失败", failure: failure,
                                     identifier: "home.hotReviews.error")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task { if isActive { model.reload() } }
        .onChange(of: model.period) { _, _ in model.reload() }
        .onChange(of: model.selectedSourceID) { _, _ in model.reload() }
        .onChange(of: isActive) { _, active in
            if active { model.reload() } else { model.cancel() }
        }
        .onDisappear { model.cancel() }
    }

    private func unavailablePanel(title: String, failure: OnlineCatalogFailure, identifier: String) -> some View {
        VStack(spacing: 12) {
            ContentUnavailableView(title, systemImage: "text.bubble",
                                   description: Text(failure.errorDescription ?? "当前来源不可用。"))
                .accessibilityIdentifier(identifier)
            Button("重试", action: model.reload).buttonStyle(.bordered)
        }
    }
}

@MainActor
private final class ItemReviewsModel: ObservableObject {
    @Published private(set) var state: ExtensionLoadState<CatalogReviewsPage> = .idle
    private let repository: OnlineCatalogRepository
    private let identity: CatalogItemIdentity
    private var task: Task<Void, Never>?

    init(repository: OnlineCatalogRepository, identity: CatalogItemIdentity) {
        self.repository = repository
        self.identity = identity
    }

    func load() {
        task?.cancel()
        state = .loading
        task = Task { @MainActor in
            do {
                let response = try await repository.reviews(CatalogReviewsRequest(identity: identity))
                guard !Task.isCancelled else { return }
                state = response.value.reviews.isEmpty ? .empty : .loaded(response.value)
            } catch is CancellationError {
                return
            } catch let failure as OnlineCatalogFailure {
                state = failure.isSourceUnavailable ? .unavailable(failure) : .failed(failure)
            } catch {
                state = .failed(.network)
            }
        }
    }

    func cancel() { task?.cancel(); task = nil }
}

@MainActor
struct OnlineItemReviewsView: View {
    @StateObject private var model: ItemReviewsModel

    init(repository: OnlineCatalogRepository, identity: CatalogItemIdentity) {
        self._model = StateObject(wrappedValue: ItemReviewsModel(repository: repository, identity: identity))
    }

    var body: some View {
        Group {
            switch model.state {
            case .idle, .loading:
                ProgressView("正在读取评论…")
            case .loaded(let page):
                ForEach(page.reviews) { review in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(review.content)
                        HStack {
                            Text(review.author)
                            if let score = review.score { Text("评分 \(score)") }
                            if let date = review.publishedAt { Text(date) }
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            case .empty:
                Text("当前来源没有返回评论。")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("online.detail.reviews.empty")
            case .unavailable(let failure), .failed(let failure):
                Text(failure.errorDescription ?? "评论暂不可用。")
                    .font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("online.detail.reviews.unavailable")
            }
        }
        .task { model.load() }
        .onDisappear { model.cancel() }
    }
}

private extension OnlineCatalogFailure {
    var isSourceUnavailable: Bool {
        switch self {
        case .noProvider, .sourceSelectionRequired, .capabilityUnavailable, .capabilityNotVerified,
             .permissionDenied, .permissionNotVerified, .authenticationRequired:
            return true
        default:
            return false
        }
    }
}
