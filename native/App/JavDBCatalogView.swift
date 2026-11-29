import SwiftUI
import ArchiveCore

private enum JavDBBrowseMode: String, CaseIterable, Identifiable {
    case search = "搜索"
    case rankings = "本周排行"
    var id: String { rawValue }
}

@MainActor
struct JavDBCatalogView: View {
    @ObservedObject var model: WorkspaceModel
    @State private var mode: JavDBBrowseMode = .search
    @State private var query = ""
    @State private var zone = "all"
    @State private var movies: [JavDBMovie] = []
    @State private var selected: JavDBMovie?
    @State private var busy = false
    @State private var message = "输入关键词后点搜索，或手动加载本周排行。"
    @State private var requestTask: Task<Void, Never>?
    @State private var requestID: UUID?
    @FocusState private var searchFocused: Bool

    private let zones = ["all", "censored", "uncensored", "western", "fc2"]

    var body: some View {
        List {
            Section {
                Picker("浏览方式", selection: $mode) {
                    ForEach(JavDBBrowseMode.allCases) { item in Text(item.rawValue).tag(item) }
                }
                .pickerStyle(.segmented)
                .disabled(busy)
                Picker("分类", selection: $zone) {
                    Text("全部").tag("all")
                    Text("有码").tag("censored")
                    Text("无码").tag("uncensored")
                    Text("欧美").tag("western")
                    Text("FC2").tag("fc2")
                }
                .disabled(busy)
                if mode == .search {
                    TextField("搜索番号或关键词", text: $query)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .onSubmit { load() }
                        .disabled(busy)
                    Button("搜索", action: load).disabled(busy || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } else {
                    Button("加载本周排行", action: load).disabled(busy)
                }
            }

            if busy { ProgressView("正在连接 JavDB…") }
            if movies.isEmpty && !message.isEmpty {
                ContentUnavailableView("暂无结果", systemImage: "magnifyingglass", description: Text(message))
            }
            ForEach(movies) { movie in
                Button { selected = movie } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(movie.title).font(.headline).foregroundStyle(.primary).lineLimit(2)
                        HStack(spacing: 8) {
                            if !movie.code.isEmpty { Text(movie.code) }
                            if let date = movie.releaseDate { Text(date) }
                            if let score = movie.score { Text("评分 \(score)") }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        if !movie.cast.isEmpty {
                            Text(movie.cast.joined(separator: "、")).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Section {
                Text("数据来自 JavDB 非官方 App API。仅按需请求文字元数据；没有外部图片、视频、磁力、播放或自动保存。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("JavDB 目录")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { load() } label: { Image(systemName: "arrow.clockwise") }
                    .disabled(busy || (mode == .search && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                    .accessibilityLabel("重新加载")
            }
        }
        .sheet(item: $selected) { movie in
            NavigationStack { JavDBMovieDetailView(model: model, movie: movie) }
        }
        .onChange(of: zone) { _, _ in movies = [] }
        .onChange(of: mode) { _, _ in movies = []; message = "请手动加载结果。" }
        .onDisappear(perform: cancelLoad)
    }

    private func load() {
        guard !busy else { return }
        searchFocused = false
        busy = true
        message = ""
        let requestedMode = mode
        let requestedZone = zone
        let requestedQuery = query
        let currentID = UUID()
        requestID = currentID
        requestTask = Task { @MainActor in
            defer { finishLoad(currentID) }
            do {
                guard let token = try JavDBTokenVault.read() else {
                    movies = []
                    message = "请先在设置中连接 JavDB 账号。"
                    return
                }
                let client = try JavDBClient(token: token)
                let result: JavDBSearchPage
                switch requestedMode {
                case .search:
                    result = try await client.search(requestedQuery, zone: requestedZone)
                case .rankings:
                    result = try await client.movieRankings(zone: requestedZone, period: "week")
                }
                try Task.checkCancellation()
                guard requestID == currentID else { return }
                movies = result.movies
                message = movies.isEmpty ? "服务没有返回影片结果。" : ""
            } catch is CancellationError {
                return
            } catch is JavDBTokenVaultError {
                guard requestID == currentID else { return }
                movies = []
                message = "无法读取本机 Keychain；尚未向 JavDB 发出请求。"
            } catch let error as JavDBAPIError {
                guard requestID == currentID else { return }
                movies = []
                message = error.localizedDescription
            } catch {
                guard requestID == currentID else { return }
                movies = []
                message = "请求失败；没有写入本机资料库。"
            }
        }
    }

    private func cancelLoad() {
        requestTask?.cancel()
        requestTask = nil
        requestID = nil
        busy = false
    }

    private func finishLoad(_ currentID: UUID) {
        guard requestID == currentID else { return }
        requestTask = nil
        requestID = nil
        busy = false
    }
}

@MainActor
private struct JavDBMovieDetailView: View {
    @ObservedObject var model: WorkspaceModel
    let movie: JavDBMovie
    @Environment(\.dismiss) private var dismiss
    @State private var detail: JavDBMovie?
    @State private var reviews: [JavDBReview] = []
    @State private var loadingDetail = false
    @State private var loadingReviews = false
    @State private var reviewsLoaded = false
    @State private var message = ""
    @State private var savedMessage = ""
    @State private var detailTask: Task<Void, Never>?
    @State private var reviewTask: Task<Void, Never>?
    @State private var detailRequestID: UUID?
    @State private var reviewRequestID: UUID?

    private var displayed: JavDBMovie { detail ?? movie }

    var body: some View {
        List {
            Section("条目详情") {
                Text(displayed.title).font(.title3.bold())
                if !displayed.code.isEmpty { LabeledContent("番号", value: displayed.code) }
                if !displayed.id.isEmpty { LabeledContent("JavDB ID", value: displayed.id) }
                else { Text("此条目没有可安全访问的稳定 ID。详情和本地保存已禁用。").font(.footnote).foregroundStyle(.secondary) }
                if let date = displayed.releaseDate { LabeledContent("日期", value: date) }
                if let score = displayed.score { LabeledContent("评分", value: score) }
                if !displayed.cast.isEmpty {
                    LabeledContent("演员", value: displayed.cast.joined(separator: "、"))
                }
                if let summary = displayed.summary, !summary.isEmpty { Text(summary) }
                if loadingDetail { ProgressView("读取详情…") }
                Button("重新读取详情", action: loadDetail).disabled(loadingDetail || movie.id.isEmpty)
            }
            Section("评论") {
                Text("只按需读取第 1 页，不会自动翻页。")
                    .font(.footnote).foregroundStyle(.secondary)
                if reviewsLoaded {
                    if reviews.isEmpty { Text("服务未返回本页评论。").foregroundStyle(.secondary) }
                    ForEach(reviews) { review in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(review.author).font(.subheadline.weight(.semibold))
                                Spacer()
                                if let score = review.score { Text(score).font(.caption).foregroundStyle(.secondary) }
                            }
                            if let date = review.date { Text(date).font(.caption2).foregroundStyle(.secondary) }
                            Text(review.content).font(.body)
                        }
                    }
                } else {
                    Button("加载第 1 页评论", action: loadReviews).disabled(loadingReviews)
                }
                if loadingReviews { ProgressView() }
            }
            Section("保存") {
                Button("保存到我的本地资料", action: saveLocally)
                    .disabled(!model.ready || displayed.id.isEmpty || movie.id.isEmpty)
                if !savedMessage.isEmpty { Text(savedMessage).font(.footnote).foregroundStyle(.secondary) }
                Text("仅此按钮会写入本机 SQLite；不会把评论、评分或账号令牌同步到别处。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if !message.isEmpty { Section { Text(message).font(.footnote).foregroundStyle(.secondary) } }
        }
        .navigationTitle("JavDB 详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
        }
        .task { loadDetail() }
        .onDisappear { cancelDetail(); cancelReviews() }
    }

    private func loadDetail() {
        guard !loadingDetail, !movie.id.isEmpty else { return }
        loadingDetail = true
        let currentID = UUID()
        detailRequestID = currentID
        detailTask = Task { @MainActor in
            defer { finishDetail(currentID) }
            do {
                guard let token = try JavDBTokenVault.read() else { throw JavDBAPIError.notAuthenticated }
                let fetched = try await JavDBClient(token: token).movieDetail(id: movie.id)
                try Task.checkCancellation()
                guard detailRequestID == currentID else { return }
                detail = fetched
                message = ""
            } catch is CancellationError {
                return
            } catch is JavDBTokenVaultError {
                guard detailRequestID == currentID else { return }
                message = "无法读取本机 Keychain；尚未向 JavDB 发出请求。"
            } catch let error as JavDBAPIError {
                guard detailRequestID == currentID else { return }
                message = error.localizedDescription
            } catch {
                guard detailRequestID == currentID else { return }
                message = "无法读取详情；现有本机资料未变更。"
            }
        }
    }

    private func cancelDetail() {
        detailTask?.cancel()
        detailTask = nil
        detailRequestID = nil
        loadingDetail = false
    }

    private func finishDetail(_ currentID: UUID) {
        guard detailRequestID == currentID else { return }
        detailTask = nil
        detailRequestID = nil
        loadingDetail = false
    }

    private func loadReviews() {
        guard !loadingReviews else { return }
        loadingReviews = true
        let currentID = UUID()
        reviewRequestID = currentID
        reviewTask = Task { @MainActor in
            defer { finishReviews(currentID) }
            do {
                guard let token = try JavDBTokenVault.read() else { throw JavDBAPIError.notAuthenticated }
                let fetched = try await JavDBClient(token: token).comments(movieID: movie.id, page: 1, limit: 20)
                try Task.checkCancellation()
                guard reviewRequestID == currentID else { return }
                reviews = fetched
                reviewsLoaded = true
            } catch is CancellationError {
                return
            } catch is JavDBTokenVaultError {
                guard reviewRequestID == currentID else { return }
                message = "无法读取本机 Keychain；尚未向 JavDB 发出请求。"
            } catch let error as JavDBAPIError {
                guard reviewRequestID == currentID else { return }
                message = error.localizedDescription
            } catch {
                guard reviewRequestID == currentID else { return }
                message = "无法读取评论；没有自动请求后续页。"
            }
        }
    }

    private func cancelReviews() {
        reviewTask?.cancel()
        reviewTask = nil
        reviewRequestID = nil
        loadingReviews = false
    }

    private func finishReviews(_ currentID: UUID) {
        guard reviewRequestID == currentID else { return }
        reviewTask = nil
        reviewRequestID = nil
        loadingReviews = false
    }

    private func saveLocally() {
        do {
            let externalID = movie.id.trimmingCharacters(in: .whitespacesAndNewlines)
            let record = try LocalRecord(source: "javdb", externalID: externalID, title: displayed.title)
            let summary = [displayed.code, displayed.releaseDate, displayed.score.map { "评分 \($0)" }]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            let info = try ReferenceInfo(category: .other, summary: String(summary.prefix(2000)))
            let inserted = try model.addReference(record, info: info)
            savedMessage = inserted ? "已保存到本机资料库。" : "该条目已在本机资料库中，未覆盖现有资料。"
        } catch {
            savedMessage = "保存失败；现有资料未被覆盖。"
        }
    }
}
