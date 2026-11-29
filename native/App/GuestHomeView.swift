import SwiftUI
import Network
import UIKit
import ArchiveCore

private enum GuestHomeSection: Int, CaseIterable, Hashable {
    case footprints
    case recommended
    case rankings
    case hotReviews

    var title: String {
        switch self {
        case .footprints: return "足迹"
        case .recommended: return "推荐"
        case .rankings: return "排行榜"
        case .hotReviews: return "热评"
        }
    }

    var accessibilityKey: String {
        switch self {
        case .footprints: return "footprints"
        case .recommended: return "recommended"
        case .rankings: return "rankings"
        case .hotReviews: return "hotReviews"
        }
    }
}

private enum GuestHomeFeedState: Equatable {
    case idle
    case loading
    case loaded([OnlineCatalogItem], origin: CatalogDataOrigin)
    case empty
    case unavailable
    case offline
    case failed(OnlineCatalogFailure)
}

@MainActor
private final class GuestHomeFeedModel: ObservableObject {
    @Published private(set) var state: GuestHomeFeedState = .idle

    private let repository: OnlineCatalogRepository
    private var hasAttemptedLoad = false
    private var requestGeneration = 0

    #if DEBUG
    private let uiTestStateOverride: GuestHomeFeedState?
    #endif

    init(repository: OnlineCatalogRepository) {
        self.repository = repository
        #if DEBUG
        let override = Self.stateOverrideFromLaunchArguments()
        self.uiTestStateOverride = override
        if let override { state = override }
        #endif
    }

    func load(isOffline: Bool?, force: Bool = false) async {
        #if DEBUG
        if let uiTestStateOverride {
            state = uiTestStateOverride
            return
        }
        #endif

        requestGeneration += 1
        let generation = requestGeneration
        guard let isOffline else {
            state = .loading
            return
        }
        if isOffline {
            state = .offline
            return
        }
        guard force || !hasAttemptedLoad || state == .offline else { return }

        hasAttemptedLoad = true
        state = .loading
        do {
            let request = try CatalogBrowseRequest(feed: .recommended)
            let result = try await repository.browse(request)
            guard generation == requestGeneration, !Task.isCancelled else { return }
            if result.value.items.isEmpty {
                state = .empty
            } else {
                state = .loaded(result.value.items, origin: result.origin)
            }
        } catch is CancellationError {
            guard generation == requestGeneration else { return }
            hasAttemptedLoad = false
            state = .idle
        } catch let failure as OnlineCatalogFailure {
            guard generation == requestGeneration else { return }
            switch failure {
            case .noProvider, .sourceSelectionRequired, .capabilityUnavailable,
                 .capabilityNotVerified, .permissionDenied, .permissionNotVerified,
                 .authenticationRequired:
                state = .unavailable
            default:
                state = .failed(failure)
            }
        } catch {
            guard generation == requestGeneration else { return }
            state = .failed(.network)
        }
    }

    #if DEBUG
    private static func stateOverrideFromLaunchArguments() -> GuestHomeFeedState? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-home-ui-state"),
              arguments.indices.contains(index + 1) else { return nil }
        switch arguments[index + 1] {
        case "loading": return .loading
        case "empty": return .empty
        case "error": return .failed(.network)
        default: return nil
        }
    }
    #endif
}

@MainActor
private final class HomeConnectivityMonitor: ObservableObject {
    @Published private(set) var isOffline: Bool?

    private let monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "org.javconnect.home-connectivity")

    init(forceOffline: Bool? = nil) {
        if let forceOffline {
            self.isOffline = forceOffline
            self.monitor = nil
            return
        }
        self.isOffline = nil
        let monitor = NWPathMonitor()
        self.monitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            let offline = path.status != .satisfied
            Task { @MainActor [weak self] in
                self?.isOffline = offline
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor?.cancel()
    }
}

@MainActor
struct GuestHomeView: View {
    @Binding var selection: Int
    @ObservedObject var workspace: WorkspaceModel
    @State private var activeSection: GuestHomeSection = .recommended

    @StateObject private var feed: GuestHomeFeedModel
    @StateObject private var connectivity: HomeConnectivityMonitor
    @Environment(\.colorScheme) private var colorScheme

    private let repository: OnlineCatalogRepository
    private let historyStore: CatalogBrowsingHistoryStore
    private let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: 3)

    init(repository: OnlineCatalogRepository, workspace: WorkspaceModel,
         historyStore: CatalogBrowsingHistoryStore, selection: Binding<Int>) {
        self.repository = repository
        self.workspace = workspace
        self.historyStore = historyStore
        self._selection = selection
        self._feed = StateObject(wrappedValue: GuestHomeFeedModel(repository: repository))
        self._connectivity = StateObject(wrappedValue: HomeConnectivityMonitor(forceOffline: Self.uiTestNetworkOverride))
    }

    private var homeBackground: Color {
        colorScheme == .dark ? Color(uiColor: .systemBackground) : Color(red: 0.97, green: 0.97, blue: 0.97)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                homeHeader
                HStack(spacing: 0) {
                    ForEach(GuestHomeSection.allCases, id: \.self) { section in
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) { activeSection = section }
                        } label: {
                            VStack(spacing: 9) {
                                Text(section.title)
                                    .font(.subheadline.weight(activeSection == section ? .semibold : .regular))
                                    .foregroundStyle(activeSection == section ? Color.accentColor : Color.secondary)
                                    .accessibilityIdentifier("home.section.\(section.accessibilityKey)")
                                Capsule()
                                    .fill(activeSection == section ? Color.accentColor : .clear)
                                    .frame(width: section == activeSection ? 34 : 0, height: 4)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home.tab.\(section.accessibilityKey)")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("home.sections")
                Divider().padding(.top, 8)
                TabView(selection: $activeSection) {
                    FootprintsView(repository: repository, workspace: workspace, historyStore: historyStore)
                        .tag(GuestHomeSection.footprints)
                    feedContent.tag(GuestHomeSection.recommended)
                    OnlineRankingsView(repository: repository, workspace: workspace, historyStore: historyStore,
                                       isActive: activeSection == .rankings)
                        .tag(GuestHomeSection.rankings)
                    OnlineHotReviewsView(repository: repository, workspace: workspace, historyStore: historyStore,
                                         isActive: activeSection == .hotReviews)
                        .tag(GuestHomeSection.hotReviews)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            .background(homeBackground)
            .toolbar(.hidden, for: .navigationBar)
            .task { await feed.load(isOffline: connectivity.isOffline) }
            .onChange(of: connectivity.isOffline) { _, isOffline in
                Task { await feed.load(isOffline: isOffline) }
            }
        }
    }

    @ViewBuilder
    private var feedContent: some View {
        ScrollView {
            Group {
                switch feed.state {
                case .idle, .loading:
                    statePanel(
                        title: "正在加载在线资料",
                        description: "正在检查可用的数据来源。",
                        symbol: "arrow.triangle.2.circlepath",
                        identifier: "home.state.loading",
                        showsRetry: false
                    )
                case .unavailable:
                    statePanel(
                        title: "暂无已核验的在线来源",
                        description: "当前没有经核验且允许访客浏览的数据来源。这里不会用本机示例或私人资料替代在线结果。",
                        symbol: "books.vertical",
                        identifier: "home.state.unavailable",
                        showsRetry: true
                    )
                case .offline:
                    statePanel(
                        title: "当前处于离线状态",
                        description: "设备目前无法连接网络。恢复连接后可重试；私人资料仍可在“本地”中使用。",
                        symbol: "wifi.slash",
                        identifier: "home.state.offline",
                        showsRetry: true
                    )
                case .empty:
                    statePanel(
                        title: "暂无资料",
                        description: "数据来源返回了空结果。在线列表不会以本机资料填充。",
                        symbol: "tray",
                        identifier: "home.state.empty",
                        showsRetry: true
                    )
                case .failed(let failure):
                    statePanel(
                        title: "暂时无法加载在线资料",
                        description: failure.errorDescription ?? "请求失败，请稍后重试。",
                        symbol: "exclamationmark.triangle",
                        identifier: "home.state.error",
                        showsRetry: true
                    )
                case .loaded(let items, let origin):
                    loadedItems(items, origin: origin)
                }
            }
            .frame(maxWidth: 920)
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            await feed.load(isOffline: connectivity.isOffline, force: true)
        }
    }

    private var homeHeader: some View {
        HStack(spacing: 22) {
            Text("JavConnect")
                .font(.system(size: 28, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home.title")
            Spacer(minLength: 8)
            NavigationLink {
                OnlineCatalogSearchView(repository: repository, workspace: workspace, historyStore: historyStore)
            } label: {
                Image(systemName: "magnifyingglass").font(.system(size: 23, weight: .medium))
            }
            .accessibilityLabel("搜索")
            .accessibilityIdentifier("home.search")
            Button { selection = 1 } label: {
                Image(systemName: "folder").font(.system(size: 23, weight: .medium))
            }
            .accessibilityLabel("本地资料")
            .accessibilityIdentifier("home.local")
            Button { selection = 2 } label: {
                Image(systemName: "gearshape").font(.system(size: 23, weight: .medium))
            }
            .accessibilityLabel("设置")
            .accessibilityIdentifier("home.settings")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 19)
    }

    private func statePanel(title: String, description: String, symbol: String,
                            identifier: String, showsRetry: Bool) -> some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier(identifier)
            Text(description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 460)
                .accessibilityIdentifier("home.state.description")
            if showsRetry {
                Button("重试") {
                    Task {
                        await feed.load(isOffline: connectivity.isOffline, force: true)
                    }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("home.retry")
            }
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, minHeight: 390)
    }

    @ViewBuilder
    private func loadedItems(_ items: [OnlineCatalogItem], origin: CatalogDataOrigin) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("近期更新").font(.title2.bold())
                Spacer()
                if origin == .memoryCache {
                    Label("缓存", systemImage: "clock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("home.cache-indicator")
                }
            }
            LazyVGrid(columns: columns, alignment: .center, spacing: 16) {
                ForEach(items) { item in itemCard(item) }
            }
        }
    }

    private func itemCard(_ item: OnlineCatalogItem) -> some View {
        NavigationLink {
            OnlineCatalogDetailView(
                repository: repository,
                workspace: workspace,
                identity: item.identity,
                historyStore: historyStore,
                initialItem: item
            )
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.20 : 0.10))
                    .aspectRatio(0.70, contentMode: .fit)
                    .overlay {
                        Image(systemName: "books.vertical")
                            .font(.system(size: 30, weight: .regular))
                            .foregroundStyle(Color.accentColor)
                    }
                    .accessibilityHidden(true)
                Text(item.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(item.code ?? item.identity.value)
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
                if let releaseDate = item.releaseDate {
                    Text(releaseDate)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("home.item.\(item.identity.value)")
        }
        .buttonStyle(.plain)
    }

    #if DEBUG
    private static var uiTestNetworkOverride: Bool? {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-home-ui-force-offline") { return true }
        if arguments.contains("-home-ui-force-online") { return false }
        return nil
    }
    #else
    private static var uiTestNetworkOverride: Bool? { nil }
    #endif
}
