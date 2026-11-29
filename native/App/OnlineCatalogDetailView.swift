import SwiftUI
import ArchiveCore

private enum OnlineDetailState {
    case idle
    case loading
    case loaded
    case unavailable(OnlineCatalogFailure)
    case failed(OnlineCatalogFailure)
}

private enum CatalogPlaybackState {
    case unavailable
    case ready
    case loading
    case active(CatalogPlaybackAsset)
    case failed(String)
}

@MainActor
private final class OnlineCatalogDetailModel: ObservableObject {
    @Published private(set) var item: OnlineCatalogItem?
    @Published private(set) var state: OnlineDetailState = .idle
    @Published private(set) var privateSavePermission: CatalogPermissionStatus = .unverified
    @Published private(set) var playbackState: CatalogPlaybackState = .unavailable

    private let repository: OnlineCatalogRepository
    private let historyStore: CatalogBrowsingHistoryStore
    private let identity: CatalogItemIdentity
    private var hasRecordedVisit = false
    private var historyPermissionGranted = false
    private var requestGeneration = 0
    private var requestTask: Task<Void, Never>?
    private var playbackTask: Task<Void, Never>?

    init(repository: OnlineCatalogRepository, historyStore: CatalogBrowsingHistoryStore,
         identity: CatalogItemIdentity, initialItem: OnlineCatalogItem?) {
        self.repository = repository
        self.historyStore = historyStore
        self.identity = identity
        self.item = initialItem?.identity == identity ? initialItem : nil
    }

    func load() async {
        requestTask?.cancel()
        requestGeneration += 1
        let generation = requestGeneration
        state = .loading
        privateSavePermission = .unverified

        let task = Task { @MainActor in
            await performLoad(generation: generation)
        }
        requestTask = task
        await task.value
        if generation == requestGeneration {
            requestTask = nil
        }
    }

    private func performLoad(generation: Int) async {
        let sources = await repository.availableSources()
        guard generation == requestGeneration, !Task.isCancelled else { return }
        let savePermission = sources.first(where: { $0.identifier == identity.sourceID })?.permissions.privateSave ?? .unverified
        let canPlay = await repository.canRequestPlayback(for: identity)
        guard generation == requestGeneration, !Task.isCancelled else { return }
        historyPermissionGranted = await repository.canRecordBrowsingHistory(for: identity)
        guard generation == requestGeneration, !Task.isCancelled else { return }
        playbackState = canPlay ? .ready : .unavailable
        if let item { await recordVisit(item) }

        do {
            let response = try await repository.detail(for: identity)
            guard generation == requestGeneration, !Task.isCancelled else { return }
            item = response.value
            await recordVisit(response.value)
            privateSavePermission = savePermission
            state = .loaded
        } catch is CancellationError {
            guard generation == requestGeneration else { return }
            state = item == nil ? .idle : .loaded
        } catch let failure as OnlineCatalogFailure {
            guard generation == requestGeneration else { return }
            state = Self.isUnavailable(failure) ? .unavailable(failure) : .failed(failure)
        } catch {
            guard generation == requestGeneration else { return }
            state = .failed(.network)
        }
    }

    func cancel() {
        requestGeneration += 1
        requestTask?.cancel()
        requestTask = nil
        playbackTask?.cancel()
        playbackTask = nil
        if case .active = playbackState { playbackState = .ready }
    }

    func requestPlayback() {
        guard case .ready = playbackState else { return }
        playbackState = .loading
        playbackTask?.cancel()
        playbackTask = Task { @MainActor in
            do {
                let asset = try await repository.playbackAsset(for: identity)
                guard !Task.isCancelled else { return }
                playbackState = .active(asset)
            } catch let failure as OnlineCatalogFailure {
                playbackState = .failed(failure.errorDescription ?? "当前来源不允许播放。")
            } catch {
                playbackState = .failed("无法取得经授权的播放资源。")
            }
            playbackTask = nil
        }
    }

    private func recordVisit(_ item: OnlineCatalogItem) async {
        guard historyPermissionGranted, !hasRecordedVisit else { return }
        hasRecordedVisit = true
        try? await historyStore.record(identity: item.identity, title: item.title)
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
struct OnlineCatalogDetailView: View {
    @StateObject private var model: OnlineCatalogDetailModel
    @ObservedObject private var workspace: WorkspaceModel
    private let repository: OnlineCatalogRepository
    private let historyStore: CatalogBrowsingHistoryStore
    @State private var savedMessage = ""

    init(repository: OnlineCatalogRepository, workspace: WorkspaceModel,
         identity: CatalogItemIdentity, historyStore: CatalogBrowsingHistoryStore,
         initialItem: OnlineCatalogItem? = nil) {
        self.workspace = workspace
        self.repository = repository
        self.historyStore = historyStore
        self._model = StateObject(wrappedValue: OnlineCatalogDetailModel(
            repository: repository,
            historyStore: historyStore,
            identity: identity,
            initialItem: initialItem
        ))
    }

    var body: some View {
        List {
            if let item = model.item {
                detailSections(item)
                Section("评论") {
                    OnlineItemReviewsView(repository: repository, identity: item.identity)
                }
                mediaPlaybackSection
            }

            if case .loading = model.state {
                Section { ProgressView("正在读取在线详情…").accessibilityIdentifier("online.detail.state.loading") }
            } else if model.item == nil {
                detailState
            } else {
                detailRefreshState
            }

            if model.item != nil {
                privateSaveSection
            }
        }
        .navigationTitle("资料详情")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
        .refreshable { await model.load() }
        .onDisappear { model.cancel() }
    }

    @ViewBuilder
    private func detailSections(_ item: OnlineCatalogItem) -> some View {
        Section("资料信息") {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.secondary.opacity(0.08))
                .frame(maxWidth: .infinity, minHeight: 150)
                .overlay {
                    Label("来源未提供封面", systemImage: "books.vertical")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("来源未提供封面")
            Text(item.title)
                .font(.title3.bold())
                .accessibilityIdentifier("online.detail.title")
            if let code = item.code { LabeledContent("编号", value: code) }
            if let releaseDate = item.releaseDate { LabeledContent("日期", value: releaseDate) }
            if let durationSeconds = item.durationSeconds {
                LabeledContent("时长", value: formattedDuration(durationSeconds))
            }
            if let score = item.score { LabeledContent("评分", value: score) }
        }

        if !item.makers.isEmpty {
            Section("制作方") { Text(item.makers.joined(separator: "、")) }
        }
        if !item.series.isEmpty {
            Section("系列") { Text(item.series.joined(separator: "、")) }
        }
        if !item.categories.isEmpty {
            Section("分类") { Text(item.categories.joined(separator: "、")) }
        }
        if !item.cast.isEmpty {
            Section("关联人员") { Text(item.cast.joined(separator: "、")) }
        }
        if let summary = item.summary, !summary.isEmpty {
            Section("简介") { Text(summary).textSelection(.enabled) }
        }
    }

    @ViewBuilder
    private var mediaPlaybackSection: some View {
        Section("合法授权媒体播放") {
            switch model.playbackState {
            case .unavailable:
                Text("当前来源没有已核验且获准的播放能力。不会请求或构造媒体地址。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("online.detail.playback.unavailable")
            case .ready:
                Button("播放") { model.requestPlayback() }
                    .accessibilityIdentifier("online.detail.playback.start")
                Text("播放仅在来源明确声明能力并确认媒体访问许可后启用。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            case .loading:
                ProgressView("正在向已授权来源请求播放资源…")
                    .accessibilityIdentifier("online.detail.playback.loading")
            case .active(let asset):
                CatalogMediaPlayerView(asset: asset)
                    .frame(minHeight: 220)
                    .accessibilityIdentifier("online.detail.playback.player")
            case .failed(let message):
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("online.detail.playback.error")
                Button("重试播放", action: model.requestPlayback)
            }
        }
    }

    @ViewBuilder
    private var detailState: some View {
        switch model.state {
        case .idle:
            Section {
                ContentUnavailableView("等待详情", systemImage: "doc.text.magnifyingglass",
                                       description: Text("从在线搜索结果打开资料后读取详情。"))
            }
        case .loading:
            EmptyView()
        case .loaded:
            Section {
                ContentUnavailableView("详情为空", systemImage: "doc.text",
                                       description: Text("数据来源没有返回可展示的详情字段。"))
                    .accessibilityIdentifier("online.detail.state.empty")
            }
        case .unavailable(let failure):
            Section {
                ContentUnavailableView("暂无已核验的详情来源", systemImage: "network.slash",
                                       description: Text(failure.errorDescription ?? "当前来源不可用。"))
                    .accessibilityIdentifier("online.detail.state.unavailable")
                Button("重试", action: retry)
                    .accessibilityIdentifier("online.detail.retry")
            }
        case .failed(let failure):
            Section {
                ContentUnavailableView("暂时无法读取详情", systemImage: "exclamationmark.triangle",
                                       description: Text(failure.errorDescription ?? "详情读取失败；本机私人资料未受影响。"))
                    .accessibilityIdentifier("online.detail.state.error")
                Button("重试", action: retry)
                    .accessibilityIdentifier("online.detail.retry")
            }
        }
    }

    @ViewBuilder
    private var detailRefreshState: some View {
        switch model.state {
        case .loading:
            Section { ProgressView("正在更新在线详情…") }
        case .unavailable(let failure):
            Section {
                Label(failure.errorDescription ?? "无法更新在线详情。", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("重试读取详情", action: retry)
                    .accessibilityIdentifier("online.detail.retry")
            }
        case .failed(let failure):
            Section {
                Label(failure.errorDescription ?? "无法更新在线详情。", systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("重试读取详情", action: retry)
                    .accessibilityIdentifier("online.detail.retry")
            }
        case .idle, .loaded:
            EmptyView()
        }
    }

    private var privateSaveSection: some View {
        Section("本地保存") {
            switch model.privateSavePermission {
            case .permitted:
                Button("保存到本机私人资料") {
                    save(item: model.item)
                }
                .disabled(!workspace.ready || model.item == nil)
                .accessibilityIdentifier("online.detail.save-local")
                Text("只有点击此按钮才会写入本机 SQLite；在线浏览、搜索和临时缓存不会自动保存。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            case .prohibited:
                Text("当前来源不允许将在线资料保存到私人资料库。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("online.detail.save-unavailable")
            case .unverified:
                Text("当前来源尚未明确允许私人保存；浏览和详情不会写入本机资料库。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("online.detail.save-unavailable")
            }
            if !savedMessage.isEmpty {
                Text(savedMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("online.detail.save.result")
            }
        }
    }

    private func retry() {
        Task { await model.load() }
    }

    private func save(item: OnlineCatalogItem?) {
        guard model.privateSavePermission == .permitted, let item else { return }
        do {
            let inserted = try workspace.addOnlineReference(item)
            savedMessage = inserted
                ? "已保存到本机私人资料库。"
                : "该条目已存在；没有覆盖原有本机资料。"
        } catch {
            savedMessage = "保存失败；现有本机资料未被覆盖。"
        }
    }

    private func formattedDuration(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60
        return remainingSeconds == 0
            ? "\(minutes) 分钟"
            : "\(minutes) 分 \(remainingSeconds) 秒"
    }
}
