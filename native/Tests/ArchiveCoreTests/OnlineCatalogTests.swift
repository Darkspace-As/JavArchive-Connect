import Foundation
import XCTest
@testable import ArchiveCore

final class OnlineCatalogTests: XCTestCase {
    func testEmptyRepositoryReportsNoVerifiedSource() async throws {
        let repository = OnlineCatalogRepository()
        let request = try CatalogSearchRequest(query: "SYNTH-1")
        await assertFailure(.noProvider) { try await repository.search(request) }
        await assertFailure(.noProvider) { try await repository.hotReviews(CatalogHotReviewsRequest()) }
        let identity = try CatalogItemIdentity(sourceID: "fixture", value: "SYNTH-1")
        await assertFailure(.noProvider) { try await repository.playbackAsset(for: identity) }
        let canPlay = await repository.canRequestPlayback(for: identity)
        XCTAssertFalse(canPlay)
    }

    func testUnverifiedCapabilityFailsBeforeProviderIsCalled() async throws {
        let counter = RequestCounter()
        let provider = try fixtureProvider(capabilities: [:], permissions: .unverified, counter: counter)
        let repository = OnlineCatalogRepository(providers: [provider])
        let request = try CatalogSearchRequest(query: "SYNTH-1")

        await assertFailure(.capabilityNotVerified(.publicSearch)) {
            try await repository.search(request)
        }
        let requestCount = await counter.value()
        XCTAssertEqual(requestCount, 0)
    }

    func testNetworkAndDisplayPermissionsMustBeVerified() async throws {
        let counter = RequestCounter()
        let permissions = CatalogSourcePermissions(
            networkRequests: .permitted,
            metadataDisplay: .unverified,
            privateSave: .unverified,
            cache: .prohibited
        )
        let provider = try fixtureProvider(permissions: permissions, counter: counter)
        let repository = OnlineCatalogRepository(providers: [provider])
        let request = try CatalogSearchRequest(query: "SYNTH-1")

        await assertFailure(.permissionNotVerified) {
            try await repository.search(request)
        }
        let requestCount = await counter.value()
        XCTAssertEqual(requestCount, 0)
    }

    func testProhibitedNetworkPermissionNeverCallsProvider() async throws {
        let counter = RequestCounter()
        let permissions = CatalogSourcePermissions(
            networkRequests: .prohibited,
            metadataDisplay: .permitted,
            privateSave: .unverified,
            cache: .prohibited
        )
        let provider = try fixtureProvider(permissions: permissions, counter: counter)
        let repository = OnlineCatalogRepository(providers: [provider])
        let request = try CatalogSearchRequest(query: "SYNTH-1")

        await assertFailure(.permissionDenied) {
            try await repository.search(request)
        }
        let requestCount = await counter.value()
        XCTAssertEqual(requestCount, 0)
    }

    func testUnsupportedAndAuthorizationRequiredCapabilitiesFailClosed() async throws {
        let counter = RequestCounter()
        let unsupported = try fixtureProvider(
            identifier: "fixture-none",
            capabilities: [.publicSearch: .unsupported],
            counter: counter
        )
        let authorized = try fixtureProvider(
            identifier: "fixture-auth",
            capabilities: [.publicSearch: .requiresAuthorization],
            counter: counter
        )
        let repository = OnlineCatalogRepository(providers: [unsupported, authorized])
        let request = try CatalogSearchRequest(query: "SYNTH-1")

        await assertFailure(.capabilityUnavailable(.publicSearch)) {
            try await repository.search(request, sourceID: "fixture-none")
        }
        await assertFailure(.authenticationRequired(.publicSearch)) {
            try await repository.search(request, sourceID: "fixture-auth")
        }
        let requestCount = await counter.value()
        XCTAssertEqual(requestCount, 0)
    }

    func testEveryRepositoryOperationChecksCapabilityBeforeCallingProvider() async throws {
        let counter = RequestCounter()
        let provider = try fixtureProvider(capabilities: [:], counter: counter)
        let repository = OnlineCatalogRepository(providers: [provider])
        let identity = try CatalogItemIdentity(sourceID: "fixture", value: "SYNTH-1")
        let browse = try CatalogBrowseRequest()
        let search = try CatalogSearchRequest(query: "SYNTH-1")
        let ranking = try CatalogRankingRequest()
        let reviews = try CatalogReviewsRequest(identity: identity)
        let hotReviews = try CatalogHotReviewsRequest()

        await assertFailure(.capabilityNotVerified(.publicBrowsing)) { try await repository.browse(browse) }
        await assertFailure(.capabilityNotVerified(.publicSearch)) { try await repository.search(search) }
        await assertFailure(.capabilityNotVerified(.detail)) { try await repository.detail(for: identity) }
        await assertFailure(.capabilityNotVerified(.categories)) { try await repository.categories() }
        await assertFailure(.capabilityNotVerified(.rankings)) { try await repository.rankings(ranking) }
        await assertFailure(.capabilityNotVerified(.reviews)) { try await repository.reviews(reviews) }
        await assertFailure(.capabilityNotVerified(.reviews)) { try await repository.hotReviews(hotReviews) }
        await assertFailure(.capabilityNotVerified(.mediaPlayback)) { try await repository.playbackAsset(for: identity) }
        let canPlay = await repository.canRequestPlayback(for: identity)
        XCTAssertFalse(canPlay)

        let requestCount = await counter.value()
        XCTAssertEqual(requestCount, 0)
    }

    func testProviderSelectionMustBeExplicitWhenMultipleSourcesExist() async throws {
        let counter = RequestCounter()
        let first = try fixtureProvider(identifier: "fixture-a", counter: counter)
        let second = try fixtureProvider(identifier: "fixture-b", counter: counter)
        let repository = OnlineCatalogRepository(providers: [first, second])
        let request = try CatalogSearchRequest(query: "SYNTH-1")

        await assertFailure(.sourceSelectionRequired) { try await repository.search(request) }
        await assertFailure(.noProvider) {
            try await repository.search(request, sourceID: "unknown-source")
        }
        let requestCount = await counter.value()
        XCTAssertEqual(requestCount, 0)
    }

    func testCategoriesRequireExplicitProviderWhenMultipleSourcesExist() async throws {
        let counter = RequestCounter()
        let capabilities: [CatalogCapability: CatalogCapabilityAvailability] = [
            .categories: .availableToGuests
        ]
        let first = try fixtureProvider(identifier: "fixture-a", capabilities: capabilities, counter: counter)
        let second = try fixtureProvider(identifier: "fixture-b", capabilities: capabilities, counter: counter)
        let repository = OnlineCatalogRepository(providers: [first, second])

        await assertFailure(.sourceSelectionRequired) {
            try await repository.categories()
        }
        let beforeSelection = await counter.value()
        XCTAssertEqual(beforeSelection, 0)

        let result = try await repository.categories(sourceID: "fixture-b")
        XCTAssertEqual(result.value.first?.id, "fixture-category")
        let afterSelection = await counter.value()
        XCTAssertEqual(afterSelection, 1)
    }

    func testAuthorizedFixtureSearchUsesOnlyExplicitMemoryCache() async throws {
        let counter = RequestCounter()
        let permissions = permissionsWithCache(.permittedInMemory(maxAgeSeconds: 60))
        let provider = try fixtureProvider(permissions: permissions, counter: counter)
        let repository = OnlineCatalogRepository(providers: [provider], maximumMemoryEntries: 4)
        let request = try CatalogSearchRequest(query: "  SYNTH-1  ")

        let first = try await repository.search(request)
        let second = try await repository.search(request)

        XCTAssertEqual(first.value.items.map(\.title), ["Synthetic fixture title"])
        XCTAssertEqual(first.origin, .live)
        XCTAssertEqual(second.origin, .memoryCache)
        let requestCount = await counter.value()
        let cachedCount = await repository.memoryCacheEntryCount()
        let clearedCount = await repository.clearMemoryCache()
        let remainingCount = await repository.memoryCacheEntryCount()
        XCTAssertEqual(requestCount, 1)
        XCTAssertEqual(cachedCount, 1)
        XCTAssertEqual(clearedCount, 1)
        XCTAssertEqual(remainingCount, 0)
    }

    func testUnverifiedProhibitedAndZeroAgeCachePermissionsNeverStoreResults() async throws {
        let cachePermissions: [CatalogCachePermission] = [
            .unverified,
            .prohibited,
            .permittedInMemory(maxAgeSeconds: 0)
        ]
        for cachePermission in cachePermissions {
            let counter = RequestCounter()
            let provider = try fixtureProvider(
                permissions: permissionsWithCache(cachePermission),
                counter: counter
            )
            let repository = OnlineCatalogRepository(providers: [provider])
            let request = try CatalogSearchRequest(query: "SYNTH-1")

            let first = try await repository.search(request)
            let second = try await repository.search(request)

            XCTAssertEqual(first.origin, .live)
            XCTAssertEqual(second.origin, .live)
            let requestCount = await counter.value()
            let cachedCount = await repository.memoryCacheEntryCount()
            XCTAssertEqual(requestCount, 2)
            XCTAssertEqual(cachedCount, 0)
        }
    }

    func testPermittedMemoryCacheExpiresAtItsDeclaredAge() async throws {
        let counter = RequestCounter()
        let provider = try fixtureProvider(
            permissions: permissionsWithCache(.permittedInMemory(maxAgeSeconds: 30)),
            counter: counter
        )
        let clock = MutableClock(Date(timeIntervalSince1970: 1_000))
        let repository = OnlineCatalogRepository(providers: [provider], clock: { clock.now() })
        let request = try CatalogSearchRequest(query: "SYNTH-1")

        let first = try await repository.search(request)
        XCTAssertEqual(first.origin, .live)
        clock.advance(by: 31)
        let second = try await repository.search(request)
        XCTAssertEqual(second.origin, .live)
        let requestCount = await counter.value()
        XCTAssertEqual(requestCount, 2)
    }

    func testMemoryCacheEvictsOldestEntryAtConfiguredBound() async throws {
        let counter = RequestCounter()
        let provider = try fixtureProvider(
            permissions: permissionsWithCache(.permittedInMemory(maxAgeSeconds: 60)),
            counter: counter
        )
        let repository = OnlineCatalogRepository(providers: [provider], maximumMemoryEntries: 1)

        _ = try await repository.search(CatalogSearchRequest(query: "SYNTH-1"))
        _ = try await repository.search(CatalogSearchRequest(query: "SYNTH-2"))
        _ = try await repository.search(CatalogSearchRequest(query: "SYNTH-1"))

        let requestCount = await counter.value()
        let cachedCount = await repository.memoryCacheEntryCount()
        XCTAssertEqual(requestCount, 3)
        XCTAssertEqual(cachedCount, 1)
    }

    func testMismatchedSearchPageIsRejectedBeforeMemoryCaching() async throws {
        let counter = RequestCounter()
        let provider = try fixtureProvider(
            permissions: permissionsWithCache(.permittedInMemory(maxAgeSeconds: 60)),
            counter: counter
        )
        let repository = OnlineCatalogRepository(providers: [provider])
        let request = try CatalogSearchRequest(query: "SYNTH-1", page: 2)

        await assertFailure(.invalidResponse) { try await repository.search(request) }
        await assertFailure(.invalidResponse) { try await repository.search(request) }

        let requestCount = await counter.value()
        let cachedCount = await repository.memoryCacheEntryCount()
        XCTAssertEqual(requestCount, 2, "A mismatched page must not be returned from cache")
        XCTAssertEqual(cachedCount, 0)
    }

    func testCrossSourcePageIsRejectedAndNeverCached() async throws {
        let counter = RequestCounter()
        let provider = try fixtureProvider(
            permissions: permissionsWithCache(.permittedInMemory(maxAgeSeconds: 60)),
            counter: counter,
            itemSourceID: "foreign-source"
        )
        let repository = OnlineCatalogRepository(providers: [provider])
        let request = try CatalogSearchRequest(query: "SYNTH-1")

        await assertFailure(.invalidResponse) { try await repository.search(request) }
        let requestCount = await counter.value()
        let cachedCount = await repository.memoryCacheEntryCount()
        XCTAssertEqual(requestCount, 1)
        XCTAssertEqual(cachedCount, 0)
    }

    func testPrivateSavePermissionDoesNotBypassUnverifiedDetailCapability() async throws {
        let counter = RequestCounter()
        let permissions = CatalogSourcePermissions(
            networkRequests: .permitted,
            metadataDisplay: .permitted,
            privateSave: .permitted,
            cache: .prohibited
        )
        let provider = try fixtureProvider(
            capabilities: [.detail: .unverified],
            permissions: permissions,
            counter: counter
        )
        let repository = OnlineCatalogRepository(providers: [provider])
        let identity = try CatalogItemIdentity(sourceID: "fixture", value: "SYNTH-1")

        await assertFailure(.capabilityNotVerified(.detail)) {
            try await repository.detail(for: identity)
        }

        let requestCount = await counter.value()
        XCTAssertEqual(provider.descriptor.permissions.privateSave, .permitted)
        XCTAssertEqual(requestCount, 0)
    }

    func testDetailAndReviewsRejectMismatchedResponseIdentity() async throws {
        let counter = RequestCounter()
        let requestedIdentity = try CatalogItemIdentity(sourceID: "fixture", value: "REQUESTED")
        let wrongReviewIdentity = try CatalogItemIdentity(sourceID: "fixture", value: "OTHER")
        let provider = try fixtureProvider(
            capabilities: [.detail: .availableToGuests, .reviews: .availableToGuests],
            counter: counter,
            reviewIdentityOverride: wrongReviewIdentity
        )
        let repository = OnlineCatalogRepository(providers: [provider])
        let reviewRequest = try CatalogReviewsRequest(identity: requestedIdentity)

        await assertFailure(.invalidResponse) {
            try await repository.detail(for: requestedIdentity)
        }
        await assertFailure(.invalidResponse) {
            try await repository.reviews(reviewRequest)
        }
        let requestCount = await counter.value()
        XCTAssertEqual(requestCount, 2)
    }

    func testPlaybackRequiresExplicitCapabilityAndSeparatePlaybackPermission() async throws {
        let identity = try CatalogItemIdentity(sourceID: "fixture", value: "SYNTH-1")
        let counter = RequestCounter()
        let playbackPermissions = CatalogSourcePermissions(
            networkRequests: .permitted,
            metadataDisplay: .permitted,
            privateSave: .unverified,
            cache: .prohibited,
            mediaPlayback: .unverified
        )
        let provider = try fixtureProvider(
            capabilities: [.mediaPlayback: .availableToGuests],
            permissions: playbackPermissions,
            counter: counter
        )
        let repository = OnlineCatalogRepository(providers: [provider])

        let unverifiedCanPlay = await repository.canRequestPlayback(for: identity)
        XCTAssertFalse(unverifiedCanPlay)
        await assertFailure(.permissionNotVerified) {
            try await repository.playbackAsset(for: identity)
        }
        let playbackCalls = await counter.value()
        XCTAssertEqual(playbackCalls, 0, "Unverified playback permission must stop before the provider")
    }

    func testBrowsingHistoryRequiresSeparateExplicitPermissionWithoutCallingProvider() async throws {
        let identity = try CatalogItemIdentity(sourceID: "fixture", value: "SYNTH-1")
        let counter = RequestCounter()
        let unverifiedProvider = try fixtureProvider(counter: counter)
        let unverifiedRepository = OnlineCatalogRepository(providers: [unverifiedProvider])
        let unverifiedHistory = await unverifiedRepository.canRecordBrowsingHistory(for: identity)
        XCTAssertFalse(unverifiedHistory)

        let permitted = CatalogSourcePermissions(
            networkRequests: .permitted,
            metadataDisplay: .permitted,
            privateSave: .unverified,
            cache: .prohibited,
            browsingHistory: .permitted
        )
        let permittedProvider = try fixtureProvider(permissions: permitted, counter: counter)
        let permittedRepository = OnlineCatalogRepository(providers: [permittedProvider])
        let permittedHistory = await permittedRepository.canRecordBrowsingHistory(for: identity)
        XCTAssertTrue(permittedHistory)
        let providerCalls = await counter.value()
        XCTAssertEqual(providerCalls, 0)
    }

    func testPlaybackRequiresHTTPSAndReturnsOnlyMatchingIdentity() async throws {
        let identity = try CatalogItemIdentity(sourceID: "fixture", value: "SYNTH-1")
        XCTAssertThrowsError(try CatalogPlaybackAsset(identity: identity, url: URL(string: "http://media.example/video.mp4")!))
        XCTAssertThrowsError(try CatalogPlaybackAsset(identity: identity, url: URL(string: "https://user:pass@media.example/video.mp4")!))

        let permissions = CatalogSourcePermissions(
            networkRequests: .permitted,
            metadataDisplay: .permitted,
            privateSave: .unverified,
            cache: .prohibited,
            mediaPlayback: .permitted
        )
        let capabilities: [CatalogCapability: CatalogCapabilityAvailability] = [.mediaPlayback: .availableToGuests]
        let counter = RequestCounter()
        let provider = try fixtureProvider(capabilities: capabilities, permissions: permissions, counter: counter)
        let repository = OnlineCatalogRepository(providers: [provider])

        let canPlay = await repository.canRequestPlayback(for: identity)
        XCTAssertTrue(canPlay)
        let asset = try await repository.playbackAsset(for: identity)
        XCTAssertEqual(asset.identity, identity)
        XCTAssertEqual(asset.url.scheme, "https")
        let playbackCalls = await counter.value()
        XCTAssertEqual(playbackCalls, 1)
    }

    func testPlaybackRejectsProviderResponseForAnotherIdentity() async throws {
        let identity = try CatalogItemIdentity(sourceID: "fixture", value: "SYNTH-1")
        let wrongIdentity = try CatalogItemIdentity(sourceID: "fixture", value: "OTHER-1")
        let permissions = CatalogSourcePermissions(
            networkRequests: .permitted,
            metadataDisplay: .permitted,
            cache: .prohibited,
            mediaPlayback: .permitted
        )
        let counter = RequestCounter()
        let provider = try fixtureProvider(
            capabilities: [.mediaPlayback: .availableToGuests],
            permissions: permissions,
            counter: counter,
            playbackIdentityOverride: wrongIdentity
        )
        let repository = OnlineCatalogRepository(providers: [provider])

        await assertFailure(.invalidResponse) { try await repository.playbackAsset(for: identity) }
        let calls = await counter.value()
        XCTAssertEqual(calls, 1)
    }

    func testHotReviewsRejectCrossSourceItemsAndReturnVerifiedTypedPages() async throws {
        let counter = RequestCounter()
        let capabilities: [CatalogCapability: CatalogCapabilityAvailability] = [.reviews: .availableToGuests]
        let provider = try fixtureProvider(capabilities: capabilities, counter: counter, hotReviewSourceID: "other-source")
        let repository = OnlineCatalogRepository(providers: [provider])

        await assertFailure(.invalidResponse) {
            try await repository.hotReviews(CatalogHotReviewsRequest())
        }
        let invalidSourceCalls = await counter.value()
        XCTAssertEqual(invalidSourceCalls, 1)

        let validCounter = RequestCounter()
        let validProvider = try fixtureProvider(capabilities: capabilities, counter: validCounter)
        let validRepository = OnlineCatalogRepository(providers: [validProvider])
        let response = try await validRepository.hotReviews(CatalogHotReviewsRequest(period: .monthly))
        XCTAssertEqual(response.value.page, 1)
        XCTAssertEqual(response.value.reviews.first?.itemIdentity.sourceID, "fixture")
        let validSourceCalls = await validCounter.value()
        XCTAssertEqual(validSourceCalls, 1)
    }

    func testAllVerifiedFixtureOperationsReturnTypedLiveResults() async throws {
        let counter = RequestCounter()
        let capabilities: [CatalogCapability: CatalogCapabilityAvailability] = [
            .publicBrowsing: .availableToGuests,
            .publicSearch: .availableToGuests,
            .detail: .availableToGuests,
            .categories: .availableToGuests,
            .rankings: .availableToGuests,
            .reviews: .availableToGuests
        ]
        let provider = try fixtureProvider(capabilities: capabilities, counter: counter)
        let repository = OnlineCatalogRepository(providers: [provider])
        let identity = try CatalogItemIdentity(sourceID: "fixture", value: "SYNTH-1")

        let browse = try await repository.browse(CatalogBrowseRequest())
        let search = try await repository.search(CatalogSearchRequest(query: "SYNTH-1"))
        let detail = try await repository.detail(for: identity)
        let categories = try await repository.categories()
        let rankings = try await repository.rankings(CatalogRankingRequest())
        let reviews = try await repository.reviews(CatalogReviewsRequest(identity: identity))
        let hotReviews = try await repository.hotReviews(CatalogHotReviewsRequest())

        XCTAssertEqual(browse.origin, .live)
        XCTAssertEqual(search.origin, .live)
        XCTAssertEqual(detail.value.identity, identity)
        XCTAssertEqual(categories.value.first?.id, "fixture-category")
        XCTAssertEqual(rankings.origin, .live)
        XCTAssertEqual(reviews.value.identity, identity)
        XCTAssertEqual(hotReviews.value.reviews.first?.itemIdentity, identity)
        let requestCount = await counter.value()
        XCTAssertEqual(requestCount, 7)
    }

    func testOnlineSearchDoesNotMutatePrivateSQLite() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("JavConnect-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        do {
            let catalog = try LocalCatalog(file: directory.appendingPathComponent("private.sqlite"))
            let privateRecord = try LocalRecord(source: "manual", externalID: "PRIVATE-1", title: "Private record")
            _ = try catalog.add(privateRecord)
            let countBeforeSearch = try catalog.count()
            let repository = OnlineCatalogRepository()

            await assertFailure(.noProvider) {
                try await repository.search(CatalogSearchRequest(query: "NO-LIVE-SOURCE"))
            }

            XCTAssertEqual(try catalog.count(), countBeforeSearch)
            XCTAssertEqual(try catalog.records(query: "PRIVATE-1").map(\.title), ["Private record"])
        }
    }

    func testProviderOfflineErrorMapsToNetworkWithoutCaching() async throws {
        let counter = RequestCounter()
        let provider = try fixtureProvider(counter: counter, searchFailsOffline: true)
        let repository = OnlineCatalogRepository(providers: [provider])

        await assertFailure(.network) {
            try await repository.search(CatalogSearchRequest(query: "SYNTH-1"))
        }
        let requestCount = await counter.value()
        let cachedCount = await repository.memoryCacheEntryCount()
        XCTAssertEqual(requestCount, 1)
        XCTAssertEqual(cachedCount, 0)
    }

    func testOnlineItemMappingDoesNotPersistUntilExplicitSaveAndDuplicatesDoNotOverwrite() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("JavConnect-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        do {
            let catalog = try LocalCatalog(file: directory.appendingPathComponent("private.sqlite"))
            let identity = try CatalogItemIdentity(sourceID: "fixture", value: "ITEM-1")
            let item = try OnlineCatalogItem(
                identity: identity,
                title: "Fixture title",
                code: "ITEM-1",
                releaseDate: "2024-01-02",
                durationSeconds: 120,
                score: "8.7"
            )
            let mapped = try OnlineCatalogLocalReference(item: item)

            XCTAssertEqual(try catalog.count(), 0, "Mapping is a value conversion, not a database write")
            XCTAssertTrue(try catalog.addReference(mapped.record, info: mapped.info))
            XCTAssertEqual(try catalog.count(), 1)

            let changedDuplicate = try LocalRecord(source: "fixture", externalID: "ITEM-1", title: "Changed title")
            let changedInfo = try ReferenceInfo(summary: "Changed summary")
            XCTAssertFalse(try catalog.addReference(changedDuplicate, info: changedInfo))

            let saved = try catalog.records(query: "ITEM-1", limit: 10)
            XCTAssertEqual(saved.map(\.title), ["Fixture title"])
            XCTAssertEqual(try catalog.referenceInfo(for: saved[0]).summary,
                           "ITEM-1 · 2024-01-02 · 2 分钟 · 评分 8.7")
        }
    }

    func testRequestsAndRemoteModelsRejectUnsafeOrOversizedFields() throws {
        XCTAssertThrowsError(try CatalogSearchRequest(query: "  "))
        XCTAssertThrowsError(try CatalogSearchRequest(query: String(repeating: "x", count: 201)))
        XCTAssertThrowsError(try CatalogSearchRequest(query: "x", pageSize: 101))
        XCTAssertThrowsError(try CatalogBrowseRequest(page: 0))
        XCTAssertThrowsError(try CatalogItemIdentity(sourceID: "../source", value: "ITEM-1"))
        XCTAssertThrowsError(try CatalogItemIdentity(sourceID: "fixture", value: "../item"))

        let identity = try CatalogItemIdentity(sourceID: "fixture", value: "SYNTH-1")
        XCTAssertThrowsError(try OnlineCatalogItem(identity: identity, title: String(repeating: "x", count: 501)))
        XCTAssertThrowsError(try OnlineCatalogItem(identity: identity, title: "Synthetic", summary: String(repeating: "x", count: 4_001)))
        XCTAssertThrowsError(try CatalogPage(items: [], page: 1, nextPage: 1))
        XCTAssertThrowsError(try CatalogReviewsPage(identity: identity, reviews: [], page: 1, nextPage: 1))
    }

    func testCatalogPageStableDeduplicatesDuplicateItemIdentities() throws {
        let firstIdentity = try CatalogItemIdentity(sourceID: "fixture", value: "ITEM-1")
        let otherIdentity = try CatalogItemIdentity(sourceID: "fixture", value: "ITEM-2")
        let first = try OnlineCatalogItem(identity: firstIdentity, title: "First title")
        let duplicate = try OnlineCatalogItem(identity: firstIdentity, title: "Changed duplicate")
        let other = try OnlineCatalogItem(identity: otherIdentity, title: "Other title")

        let page = try CatalogPage(items: [first, duplicate, other], page: 1)

        XCTAssertEqual(page.items.map(\.identity), [firstIdentity, otherIdentity])
        XCTAssertEqual(page.items.first?.title, "First title")
    }

    func testSearchRequestPreservesNormalizedQueryPageAndCategoryFilter() throws {
        let request = try CatalogSearchRequest(query: "  ITEM-42  ", page: 3, pageSize: 12,
                                               categoryID: "category-1")

        XCTAssertEqual(request.query, "ITEM-42")
        XCTAssertEqual(request.page, 3)
        XCTAssertEqual(request.pageSize, 12)
        XCTAssertEqual(request.categoryID, "category-1")
    }

    func testCancellationPropagatesAndDoesNotBecomeNetworkFailure() async throws {
        let counter = RequestCounter()
        let provider = try fixtureProvider(
            permissions: permittedPermissions(),
            counter: counter,
            delayNanoseconds: 2_000_000_000
        )
        let repository = OnlineCatalogRepository(providers: [provider])
        let request = try CatalogSearchRequest(query: "SYNTH-1")
        let task = Task { try await repository.search(request) }
        try await Task.sleep(nanoseconds: 25_000_000)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("expected cancellation")
        } catch is CancellationError {
            // Cancellation remains distinguishable from an ordinary network error.
        }
    }

    private func assertFailure<Value: Sendable>(
        _ expected: OnlineCatalogFailure,
        operation: () async throws -> Value,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await operation()
            XCTFail("expected \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? OnlineCatalogFailure, expected, file: file, line: line)
        }
    }

    private func fixtureProvider(
        identifier: String = "fixture",
        capabilities: [CatalogCapability: CatalogCapabilityAvailability] = [.publicSearch: .availableToGuests],
        permissions: CatalogSourcePermissions? = nil,
        counter: RequestCounter,
        itemSourceID: String? = nil,
        itemValue: String = "SYNTH-1",
        reviewIdentityOverride: CatalogItemIdentity? = nil,
        hotReviewSourceID: String? = nil,
        playbackIdentityOverride: CatalogItemIdentity? = nil,
        searchFailsOffline: Bool = false,
        delayNanoseconds: UInt64 = 0
    ) throws -> FixtureProvider {
        let descriptor = CatalogProviderDescriptor(
            identifier: identifier,
            displayName: "Synthetic fixture only",
            capabilities: capabilities,
            permissions: permissions ?? permittedPermissions()
        )
        let identity = try CatalogItemIdentity(sourceID: itemSourceID ?? identifier, value: itemValue)
        let item = try OnlineCatalogItem(identity: identity, title: "Synthetic fixture title", code: "SYNTH-1")
        let page = try CatalogPage(items: [item], page: 1)
        return FixtureProvider(
            descriptor: descriptor,
            counter: counter,
            item: item,
            page: page,
            reviewIdentityOverride: reviewIdentityOverride,
            hotReviewSourceID: hotReviewSourceID,
            playbackIdentityOverride: playbackIdentityOverride,
            searchFailsOffline: searchFailsOffline,
            delayNanoseconds: delayNanoseconds
        )
    }

    private func permittedPermissions() -> CatalogSourcePermissions {
        permissionsWithCache(.prohibited)
    }

    private func permissionsWithCache(_ cache: CatalogCachePermission) -> CatalogSourcePermissions {
        CatalogSourcePermissions(
            networkRequests: .permitted,
            metadataDisplay: .permitted,
            privateSave: .unverified,
            cache: cache
        )
    }
}

private actor RequestCounter {
    private var count = 0
    func increment() { count += 1 }
    func value() -> Int { count }
}

private struct FixtureProvider: CatalogProvider {
    let descriptor: CatalogProviderDescriptor
    let counter: RequestCounter
    let item: OnlineCatalogItem
    let page: CatalogPage
    let reviewIdentityOverride: CatalogItemIdentity?
    let hotReviewSourceID: String?
    let playbackIdentityOverride: CatalogItemIdentity?
    let searchFailsOffline: Bool
    let delayNanoseconds: UInt64

    func browse(_ request: CatalogBrowseRequest) async throws -> CatalogPage {
        await counter.increment()
        return page
    }

    func search(_ request: CatalogSearchRequest) async throws -> CatalogPage {
        await counter.increment()
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        if searchFailsOffline { throw URLError(.notConnectedToInternet) }
        return page
    }

    func detail(for identity: CatalogItemIdentity) async throws -> OnlineCatalogItem {
        await counter.increment()
        return item
    }

    func categories() async throws -> [CatalogCategory] {
        await counter.increment()
        return [try CatalogCategory(id: "fixture-category", name: "Synthetic category")]
    }

    func rankings(_ request: CatalogRankingRequest) async throws -> CatalogPage {
        await counter.increment()
        return page
    }

    func reviews(_ request: CatalogReviewsRequest) async throws -> CatalogReviewsPage {
        await counter.increment()
        return try CatalogReviewsPage(
            identity: reviewIdentityOverride ?? request.identity,
            reviews: [],
            page: request.page
        )
    }

    func hotReviews(_ request: CatalogHotReviewsRequest) async throws -> CatalogHotReviewsPage {
        await counter.increment()
        let identity = try CatalogItemIdentity(sourceID: hotReviewSourceID ?? descriptor.identifier, value: "SYNTH-1")
        let review = try CatalogReview(id: "fixture-review", author: "Fixture reader", content: "Synthetic review fixture")
        let featured = try CatalogHotReview(itemIdentity: identity, itemTitle: "Synthetic fixture title", review: review)
        return try CatalogHotReviewsPage(reviews: [featured], page: request.page)
    }

    func playbackAsset(for identity: CatalogItemIdentity) async throws -> CatalogPlaybackAsset {
        await counter.increment()
        return try CatalogPlaybackAsset(
            identity: playbackIdentityOverride ?? identity,
            url: URL(string: "https://media.example.invalid/fixture.mp4")!,
            contentType: "video/mp4"
        )
    }
}

private final class MutableClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date

    init(_ date: Date) { self.date = date }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return date
    }

    func advance(by seconds: TimeInterval) {
        lock.lock()
        date.addTimeInterval(seconds)
        lock.unlock()
    }
}
