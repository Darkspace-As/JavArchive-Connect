import Foundation

/// Coordinates provider selection, capability checks and transient online results.
/// The default repository has no providers. It never falls back to local records
/// or bundled examples, and its cache is in-memory only.
public actor OnlineCatalogRepository {
    private struct CachedPage {
        let page: CatalogPage
        let storedAt: Date
    }

    private enum CacheKey: Hashable {
        case browse(sourceID: String, request: CatalogBrowseRequest)
        case search(sourceID: String, request: CatalogSearchRequest)
        case rankings(sourceID: String, request: CatalogRankingRequest)
    }

    private let providers: [any CatalogProvider]
    private let maximumMemoryEntries: Int
    private let clock: @Sendable () -> Date
    private var pageCache: [CacheKey: CachedPage] = [:]
    private var cacheOrder: [CacheKey] = []

    public init(providers: [any CatalogProvider] = [], maximumMemoryEntries: Int = 100,
                clock: @escaping @Sendable () -> Date = { Date() }) {
        self.providers = providers
        self.maximumMemoryEntries = min(max(0, maximumMemoryEntries), 500)
        self.clock = clock
    }

    public func availableSources() -> [CatalogProviderDescriptor] {
        providers.map(\.descriptor)
    }

    public func browse(_ request: CatalogBrowseRequest, sourceID: String? = nil) async throws -> CatalogRepositoryResult<CatalogPage> {
        let provider = try authorizedProvider(for: .publicBrowsing, sourceID: sourceID)
        let key = CacheKey.browse(sourceID: provider.descriptor.identifier, request: request)
        return try await fetchPage(key: key, expectedPage: request.page, provider: provider) {
            try await provider.browse(request)
        }
    }

    public func search(_ request: CatalogSearchRequest, sourceID: String? = nil) async throws -> CatalogRepositoryResult<CatalogPage> {
        let provider = try authorizedProvider(for: .publicSearch, sourceID: sourceID)
        let key = CacheKey.search(sourceID: provider.descriptor.identifier, request: request)
        return try await fetchPage(key: key, expectedPage: request.page, provider: provider) {
            try await provider.search(request)
        }
    }

    public func detail(for identity: CatalogItemIdentity, sourceID: String? = nil) async throws -> CatalogRepositoryResult<OnlineCatalogItem> {
        let provider = try authorizedProvider(for: .detail, sourceID: sourceID ?? identity.sourceID)
        guard provider.descriptor.identifier == identity.sourceID else {
            throw OnlineCatalogFailure.invalidRequest
        }
        let item = try await perform { try await provider.detail(for: identity) }
        guard item.identity == identity else { throw OnlineCatalogFailure.invalidResponse }
        return CatalogRepositoryResult(value: item, origin: .live)
    }

    public func categories(sourceID: String? = nil) async throws -> CatalogRepositoryResult<[CatalogCategory]> {
        let provider = try authorizedProvider(for: .categories, sourceID: sourceID)
        let values = try await perform { try await provider.categories() }
        return CatalogRepositoryResult(value: values, origin: .live)
    }

    public func rankings(_ request: CatalogRankingRequest, sourceID: String? = nil) async throws -> CatalogRepositoryResult<CatalogPage> {
        let provider = try authorizedProvider(for: .rankings, sourceID: sourceID)
        let key = CacheKey.rankings(sourceID: provider.descriptor.identifier, request: request)
        return try await fetchPage(key: key, expectedPage: request.page, provider: provider) {
            try await provider.rankings(request)
        }
    }

    public func reviews(_ request: CatalogReviewsRequest, sourceID: String? = nil) async throws -> CatalogRepositoryResult<CatalogReviewsPage> {
        let provider = try authorizedProvider(for: .reviews, sourceID: sourceID ?? request.identity.sourceID)
        guard provider.descriptor.identifier == request.identity.sourceID else {
            throw OnlineCatalogFailure.invalidRequest
        }
        let page = try await perform { try await provider.reviews(request) }
        guard page.identity == request.identity else { throw OnlineCatalogFailure.invalidResponse }
        return CatalogRepositoryResult(value: page, origin: .live)
    }

    public func hotReviews(_ request: CatalogHotReviewsRequest, sourceID: String? = nil) async throws -> CatalogRepositoryResult<CatalogHotReviewsPage> {
        let provider = try authorizedProvider(for: .reviews, sourceID: sourceID)
        let page = try await perform { try await provider.hotReviews(request) }
        guard page.page == request.page,
              page.reviews.allSatisfy({ $0.itemIdentity.sourceID == provider.descriptor.identifier }) else {
            throw OnlineCatalogFailure.invalidResponse
        }
        return CatalogRepositoryResult(value: page, origin: .live)
    }

    /// This is a local descriptor check only; it never invokes the provider or
    /// requests a media URL. The actual request is still gated in `playbackAsset`.
    public func canRequestPlayback(for identity: CatalogItemIdentity) -> Bool {
        let matches = providers.filter { $0.descriptor.identifier == identity.sourceID }
        guard matches.count == 1, let descriptor = matches.first?.descriptor else { return false }
        return descriptor.availability(of: .mediaPlayback) == .availableToGuests &&
            descriptor.permissions.networkRequests == .permitted &&
            descriptor.permissions.metadataDisplay == .permitted &&
            descriptor.permissions.mediaPlayback == .permitted
    }

    /// History eligibility is descriptor-only and never invokes a provider. A
    /// user's opt-in cannot override a source's unverified or prohibited retention policy.
    public func canRecordBrowsingHistory(for identity: CatalogItemIdentity) -> Bool {
        let matches = providers.filter { $0.descriptor.identifier == identity.sourceID }
        guard matches.count == 1, let descriptor = matches.first?.descriptor else { return false }
        return descriptor.permissions.metadataDisplay == .permitted &&
            descriptor.permissions.browsingHistory == .permitted
    }

    public func playbackAsset(for identity: CatalogItemIdentity, sourceID: String? = nil) async throws -> CatalogPlaybackAsset {
        let provider = try authorizedProvider(for: .mediaPlayback, sourceID: sourceID ?? identity.sourceID)
        guard provider.descriptor.identifier == identity.sourceID else {
            throw OnlineCatalogFailure.invalidRequest
        }
        try requirePermission(provider.descriptor.permissions.mediaPlayback)
        let asset = try await perform { try await provider.playbackAsset(for: identity) }
        guard asset.identity == identity else { throw OnlineCatalogFailure.invalidResponse }
        return asset
    }

    /// Removes transient network result pages only. The private SQLite library and
    /// its backups are not read or modified by this operation.
    @discardableResult
    public func clearMemoryCache() -> Int {
        let removed = pageCache.count
        pageCache.removeAll(keepingCapacity: false)
        cacheOrder.removeAll(keepingCapacity: false)
        return removed
    }

    public func memoryCacheEntryCount() -> Int {
        pageCache.count
    }

    private func authorizedProvider(for capability: CatalogCapability, sourceID: String?) throws -> any CatalogProvider {
        let provider = try selectProvider(sourceID: sourceID)
        switch provider.descriptor.availability(of: capability) {
        case .availableToGuests:
            break
        case .requiresAuthorization:
            throw OnlineCatalogFailure.authenticationRequired(capability)
        case .unsupported:
            throw OnlineCatalogFailure.capabilityUnavailable(capability)
        case .unverified:
            throw OnlineCatalogFailure.capabilityNotVerified(capability)
        }
        try requirePermission(provider.descriptor.permissions.networkRequests)
        try requirePermission(provider.descriptor.permissions.metadataDisplay)
        return provider
    }

    private func selectProvider(sourceID: String?) throws -> any CatalogProvider {
        guard !providers.isEmpty else { throw OnlineCatalogFailure.noProvider }
        if let sourceID {
            let matches = providers.filter { $0.descriptor.identifier == sourceID }
            guard matches.count == 1 else {
                if matches.isEmpty { throw OnlineCatalogFailure.noProvider }
                throw OnlineCatalogFailure.sourceSelectionRequired
            }
            return matches[0]
        }
        guard providers.count == 1, let onlyProvider = providers.first else {
            throw OnlineCatalogFailure.sourceSelectionRequired
        }
        return onlyProvider
    }

    private func requirePermission(_ status: CatalogPermissionStatus) throws {
        switch status {
        case .permitted:
            return
        case .prohibited:
            throw OnlineCatalogFailure.permissionDenied
        case .unverified:
            throw OnlineCatalogFailure.permissionNotVerified
        }
    }

    private func fetchPage(key: CacheKey, expectedPage: Int, provider: any CatalogProvider,
                           operation: () async throws -> CatalogPage) async throws -> CatalogRepositoryResult<CatalogPage> {
        let permittedAge = permittedMemoryCacheAge(provider.descriptor.permissions.cache)
        if let permittedAge, let cached = cachedPage(for: key, maximumAgeSeconds: permittedAge) {
            return CatalogRepositoryResult(value: cached, origin: .memoryCache)
        }
        let page = try await perform(operation)
        guard page.page == expectedPage else { throw OnlineCatalogFailure.invalidResponse }
        guard page.items.allSatisfy({ $0.identity.sourceID == provider.descriptor.identifier }) else {
            throw OnlineCatalogFailure.invalidResponse
        }
        if let permittedAge {
            insert(page, for: key, maximumAgeSeconds: permittedAge)
        }
        return CatalogRepositoryResult(value: page, origin: .live)
    }

    private func permittedMemoryCacheAge(_ permission: CatalogCachePermission) -> Int? {
        guard case let .permittedInMemory(maxAgeSeconds) = permission,
              maxAgeSeconds > 0, maximumMemoryEntries > 0 else { return nil }
        return maxAgeSeconds
    }

    private func cachedPage(for key: CacheKey, maximumAgeSeconds: Int) -> CatalogPage? {
        guard let entry = pageCache[key] else { return nil }
        let age = clock().timeIntervalSince(entry.storedAt)
        guard age >= 0, age <= TimeInterval(maximumAgeSeconds) else {
            pageCache.removeValue(forKey: key)
            cacheOrder.removeAll { $0 == key }
            return nil
        }
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        return entry.page
    }

    private func insert(_ page: CatalogPage, for key: CacheKey, maximumAgeSeconds: Int) {
        guard maximumAgeSeconds > 0, maximumMemoryEntries > 0 else { return }
        pageCache[key] = CachedPage(page: page, storedAt: clock())
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        while cacheOrder.count > maximumMemoryEntries {
            let oldest = cacheOrder.removeFirst()
            pageCache.removeValue(forKey: oldest)
        }
    }

    private func perform<Value: Sendable>(_ operation: () async throws -> Value) async throws -> Value {
        do {
            try Task.checkCancellation()
            let value = try await operation()
            try Task.checkCancellation()
            return value
        } catch is CancellationError {
            throw CancellationError()
        } catch let failure as OnlineCatalogFailure {
            throw failure
        } catch {
            // Do not leak raw provider errors, response bodies or credentials.
            throw OnlineCatalogFailure.network
        }
    }
}
