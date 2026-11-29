import SwiftUI
import ArchiveCore

private enum OnlineSearchState {
    case idle
    case loading
    case loaded
    case empty
    case unavailable(OnlineCatalogFailure)
    case failed(OnlineCatalogFailure)
}

private enum OnlineCategoryState {
    case loading
    case loaded
    case empty
    case unavailable(OnlineCatalogFailure)
}

@MainActor
private final class OnlineCatalogSearchModel: ObservableObject {
    @Published var query = ""
    @Published var selectedCategoryID: String?
    @Published var selectedSourceID: String?
    @Published private(set) var sources: [CatalogProviderDescriptor] = []
    @Published private(set) var categories: [CatalogCategory] = []
    @Published private(set) var categoryState: OnlineCategoryState = .loading
    @Published private(set) var state: OnlineSearchState = .idle
    @Published private(set) var results: [OnlineCatalogItem] = []
    @Published private(set) var nextPage: Int?
    @Published private(set) var resultOrigin: CatalogDataOrigin?
    @Published private(set) var isLoadingMore = false
    @Published private(set) var pageFailure: OnlineCatalogFailure?

    private let repository: OnlineCatalogRepository
    private var categoryGeneration = 0
    private var searchGeneration = 0
    private var categoryTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var pageTask: Task<Void, Never>?

    init(repository: OnlineCatalogRepository) {
        self.repository = repository
    }

    func loadCategories() {
        categoryGeneration += 1
        let generation = categoryGeneration
        categoryTask?.cancel()
        categoryState = .loading
        categoryTask = Task { @MainActor in
            do {
                let availableSources = await repository.availableSources()
                guard generation == categoryGeneration, !Task.isCancelled else { return }
                sources = availableSources
                if let selectedSourceID,
                   !sources.contains(where: { $0.identifier == selectedSourceID }) {
                    self.selectedSourceID = nil
                }
                if sources.count > 1 && selectedSourceID == nil {
                    categories = []
                    categoryState = .unavailable(.sourceSelectionRequired)
                    return
                }
                let response = try await repository.categories(sourceID: effectiveSourceID)
                guard generation == categoryGeneration, !Task.isCancelled else { return }
                categories = response.value
                if let selectedCategoryID,
                   !categories.contains(where: { $0.id == selectedCategoryID }) {
                    self.selectedCategoryID = nil
                }
                categoryState = categories.isEmpty ? .empty : .loaded
            } catch is CancellationError {
                guard generation == categoryGeneration else { return }
                categoryState = .empty
            } catch let failure as OnlineCatalogFailure {
                guard generation == categoryGeneration else { return }
                categories = []
                categoryState = .unavailable(failure)
            } catch {
                guard generation == categoryGeneration else { return }
                categories = []
                categoryState = .unavailable(.network)
            }
        }
    }

    func sourceSelectionChanged() {
        criteriaChanged()
        loadCategories()
    }

    func criteriaChanged() {
        searchGeneration += 1
        searchTask?.cancel()
        pageTask?.cancel()
        searchTask = nil
        pageTask = nil
        isLoadingMore = false
        pageFailure = nil
        results = []
        nextPage = nil
        resultOrigin = nil
        state = .idle
    }

    func submitSearch() {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchGeneration += 1
        let generation = searchGeneration
        searchTask?.cancel()
        pageTask?.cancel()
        searchTask = nil
        pageTask = nil
        isLoadingMore = false
        pageFailure = nil
        results = []
        nextPage = nil
        resultOrigin = nil

        guard !normalizedQuery.isEmpty else {
            state = .idle
            return
        }

        let request: CatalogSearchRequest
        do {
            request = try CatalogSearchRequest(query: normalizedQuery, page: 1, pageSize: 24,
                                               categoryID: selectedCategoryID)
        } catch let failure as OnlineCatalogFailure {
            state = .failed(failure)
            return
        } catch {
            state = .failed(.invalidRequest)
            return
        }

        state = .loading
        searchTask = Task { @MainActor in
            await load(request, generation: generation, appending: false)
            if generation == searchGeneration { searchTask = nil }
        }
    }

    func loadNextPage() {
        guard let nextPage, !isLoadingMore, canLoadMoreFromCurrentState else { return }
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else { return }
        let request: CatalogSearchRequest
        do {
            request = try CatalogSearchRequest(query: normalizedQuery, page: nextPage, pageSize: 24,
                                               categoryID: selectedCategoryID)
        } catch let failure as OnlineCatalogFailure {
            pageFailure = failure
            return
        } catch {
            pageFailure = .invalidRequest
            return
        }

        let generation = searchGeneration
        pageFailure = nil
        isLoadingMore = true
        pageTask?.cancel()
        pageTask = Task { @MainActor in
            await load(request, generation: generation, appending: true)
            if generation == searchGeneration {
                isLoadingMore = false
                pageTask = nil
            }
        }
    }

    func retryNextPage() {
        loadNextPage()
    }

    func cancel() {
        categoryGeneration += 1
        searchGeneration += 1
        categoryTask?.cancel()
        searchTask?.cancel()
        pageTask?.cancel()
        categoryTask = nil
        searchTask = nil
        pageTask = nil
        isLoadingMore = false
    }

    private var canLoadMoreFromCurrentState: Bool {
        switch state {
        case .loaded, .empty: return true
        default: return false
        }
    }

    private func load(_ request: CatalogSearchRequest, generation: Int, appending: Bool) async {
        do {
            let response = try await repository.search(request, sourceID: effectiveSourceID)
            guard generation == searchGeneration, !Task.isCancelled else { return }
            guard response.value.page == request.page else { throw OnlineCatalogFailure.invalidResponse }

            if appending {
                var knownIdentities = Set(results.map(\.identity))
                results.append(contentsOf: response.value.items.filter {
                    knownIdentities.insert($0.identity).inserted
                })
                if response.origin == .memoryCache { resultOrigin = .memoryCache }
            } else {
                var knownIdentities = Set<CatalogItemIdentity>()
                results = response.value.items.filter { knownIdentities.insert($0.identity).inserted }
                resultOrigin = response.origin
            }
            nextPage = response.value.nextPage
            pageFailure = nil
            state = results.isEmpty ? .empty : .loaded
        } catch is CancellationError {
            guard generation == searchGeneration else { return }
            if appending {
                pageFailure = .network
            } else {
                state = .idle
            }
        } catch let failure as OnlineCatalogFailure {
            guard generation == searchGeneration else { return }
            if appending {
                pageFailure = failure
            } else if Self.isUnavailable(failure) {
                state = .unavailable(failure)
            } else {
                state = .failed(failure)
            }
        } catch {
            guard generation == searchGeneration else { return }
            if appending {
                pageFailure = .network
            } else {
                state = .failed(.network)
            }
        }
    }

    private var effectiveSourceID: String? {
        if sources.count == 1 { return sources[0].identifier }
        return selectedSourceID
    }

    static func isUnavailable(_ failure: OnlineCatalogFailure) -> Bool {
        switch failure {
        case .noProvider, .sourceSelectionRequired, .capabilityUnavailable, .capabilityNotVerified,
             .permissionDenied, .permissionNotVerified, .authenticationRequired:
            return true
        default:
            return false
        }
    }
}

@MainActor
struct OnlineCatalogSearchView: View {
    @StateObject private var model: OnlineCatalogSearchModel
    @ObservedObject private var workspace: WorkspaceModel
    @AppStorage("onlineSearchHistoryEnabled") private var historyEnabled = true
    @State private var history = UserDefaults.standard.stringArray(forKey: Self.historyKey) ?? []
    @FocusState private var searchFieldFocused: Bool

    private static let historyKey = "onlineCatalog.searchHistory"
    private let repository: OnlineCatalogRepository
    private let historyStore: CatalogBrowsingHistoryStore

    init(repository: OnlineCatalogRepository, workspace: WorkspaceModel,
         historyStore: CatalogBrowsingHistoryStore) {
        self.repository = repository
        self.workspace = workspace
        self.historyStore = historyStore
        self._model = StateObject(wrappedValue: OnlineCatalogSearchModel(repository: repository))
    }

    var body: some View {
        List {
            searchControls
            if historyEnabled && !history.isEmpty {
                historySection
            }
            searchStateContent
            resultsSection
            paginationSections
        }
        .navigationTitle("在线搜索")
        .navigationBarTitleDisplayMode(.inline)
        .task { model.loadCategories() }
        .onChange(of: model.query) { _, _ in model.criteriaChanged() }
        .onChange(of: model.selectedCategoryID) { _, _ in model.criteriaChanged() }
        .onChange(of: model.selectedSourceID) { _, _ in model.sourceSelectionChanged() }
        .onDisappear { model.cancel() }
    }

    @ViewBuilder
    private var resultsSection: some View {
        if !model.results.isEmpty {
            Section("搜索结果") {
                if model.resultOrigin == .memoryCache {
                    Label("来自获准的本机临时缓存", systemImage: "clock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("online.search.cache")
                }
                ForEach(model.results) { item in
                    NavigationLink {
                        OnlineCatalogDetailView(
                            repository: repository,
                            workspace: workspace,
                            identity: item.identity,
                            historyStore: historyStore,
                            initialItem: item
                        )
                    } label: {
                        resultRow(item)
                    }
                    .accessibilityIdentifier("online.search.item.\(item.identity.value)")
                }
            }
        }
    }

    @ViewBuilder
    private var paginationSections: some View {
        if model.isLoadingMore {
            Section { ProgressView("正在加载更多资料…") }
        }
        if let failure = model.pageFailure {
            Section {
                Text(failure.errorDescription ?? "加载下一页失败。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("重试加载更多", action: model.retryNextPage)
                    .accessibilityIdentifier("online.search.retry-more")
            }
        }
        if model.nextPage != nil {
            Section {
                Button("加载更多", action: model.loadNextPage)
                    .disabled(model.isLoadingMore)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("online.search.load-more")
            }
        }
    }

    private var searchControls: some View {
        Section("在线搜索") {
            TextField("关键词或编号", text: $model.query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFieldFocused)
                .onSubmit(performSearch)
                .accessibilityIdentifier("online.search.query")

            Picker("分类筛选", selection: $model.selectedCategoryID) {
                Text("全部分类").tag(Optional<String>.none)
                ForEach(model.categories) { category in
                    Text(category.name).tag(Optional(category.id))
                }
            }
            .disabled(model.categories.isEmpty)
            .accessibilityIdentifier("online.search.category")

            if model.sources.count == 1, let source = model.sources.first {
                LabeledContent("数据来源", value: source.displayName)
            } else if model.sources.count > 1 {
                Picker("数据来源", selection: $model.selectedSourceID) {
                    Text("请选择来源").tag(Optional<String>.none)
                    ForEach(model.sources, id: \.identifier) { source in
                        Text(source.displayName).tag(Optional(source.identifier))
                    }
                }
                .accessibilityIdentifier("online.search.source")
            } else {
                Text("当前没有注册在线数据来源。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("online.search.source.unavailable")
            }

            categoryStatus

            Button(action: performSearch) {
                Label("搜索", systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity)
            }
            .disabled(model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("online.search.submit")

            Toggle("记录本机搜索历史", isOn: $historyEnabled)
                .accessibilityIdentifier("online.search.history.toggle")
            Text("搜索历史只保存在本机，可随时关闭或清除；不会作为搜索字段上传。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var categoryStatus: some View {
        switch model.categoryState {
        case .loading:
            Label("正在读取可用分类…", systemImage: "arrow.triangle.2.circlepath")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .loaded:
            EmptyView()
        case .empty:
            Text("当前来源没有提供分类筛选。")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .unavailable(let failure):
            Text("分类筛选暂不可用：\(failure.errorDescription ?? "来源不可用。")")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("online.search.category.unavailable")
        }
    }

    private var historySection: some View {
        Section {
            ForEach(history, id: \.self) { term in
                Button {
                    model.query = term
                    searchFieldFocused = false
                } label: {
                    Label(term, systemImage: "clock.arrow.circlepath")
                        .foregroundStyle(.primary)
                }
                .accessibilityIdentifier("online.search.history.item.\(term)")
            }
            Button("清除搜索历史", role: .destructive, action: clearHistory)
                .accessibilityIdentifier("online.search.history.clear")
        } header: {
            Text("本机搜索历史")
        }
    }

    @ViewBuilder
    private var searchStateContent: some View {
        switch model.state {
        case .idle:
            Section {
                Text("输入关键词或编号，搜索仅使用经核验且允许访客访问的数据来源；本地私人资料库与在线搜索相互独立。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .loading:
            Section { ProgressView("正在搜索在线资料…").accessibilityIdentifier("online.search.state.loading") }
        case .loaded:
            EmptyView()
        case .empty:
            Section {
                ContentUnavailableView("没有匹配的在线资料", systemImage: "magnifyingglass",
                                       description: Text("数据来源返回了空结果；不会用本机私人资料或演示数据填充。"))
                    .accessibilityIdentifier("online.search.state.empty")
                Button("重新搜索", action: model.submitSearch)
                    .accessibilityIdentifier("online.search.retry")
            }
        case .unavailable(let failure):
            Section {
                ContentUnavailableView("暂无已核验的搜索来源", systemImage: "network.slash",
                                       description: Text("\(failure.errorDescription ?? "当前来源不可用。")\n搜索不会读取本机私人资料，也不会显示合成结果。"))
                    .accessibilityIdentifier("online.search.state.unavailable")
                Button("重试", action: model.submitSearch)
                    .accessibilityIdentifier("online.search.retry")
            }
        case .failed(let failure):
            Section {
                ContentUnavailableView("在线搜索失败", systemImage: "exclamationmark.triangle",
                                       description: Text(failure.errorDescription ?? "请求失败；本机私人资料未受影响。"))
                    .accessibilityIdentifier("online.search.state.error")
                Button("重试", action: model.submitSearch)
                    .accessibilityIdentifier("online.search.retry")
            }
        }
    }

    private func resultRow(_ item: OnlineCatalogItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(item.title)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(2)
            HStack(spacing: 8) {
                if let code = item.code { Text(code) }
                if let date = item.releaseDate { Text(date) }
                if let score = item.score { Text("评分 \(score)") }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if !item.cast.isEmpty {
                Text(item.cast.joined(separator: "、"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func performSearch() {
        searchFieldFocused = false
        recordAndSearch(model.query)
    }

    private func recordAndSearch(_ term: String) {
        let normalized = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return }
        if historyEnabled {
            history.removeAll { $0 == normalized }
            history.insert(normalized, at: 0)
            history = Array(history.prefix(20))
            UserDefaults.standard.set(history, forKey: Self.historyKey)
        }
        model.submitSearch()
    }

    private func clearHistory() {
        history = []
        UserDefaults.standard.removeObject(forKey: Self.historyKey)
    }
}
