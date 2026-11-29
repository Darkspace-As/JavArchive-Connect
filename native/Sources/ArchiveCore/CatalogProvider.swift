import Foundation

/// A source adapter supplies only the operations it actually implements. The
/// descriptor is checked by OnlineCatalogRepository before any method is called.
/// Implementations must honor Task cancellation and must not expose raw credentials
/// or upstream response bodies in errors.
public protocol CatalogProvider: Sendable {
    var descriptor: CatalogProviderDescriptor { get }

    func browse(_ request: CatalogBrowseRequest) async throws -> CatalogPage
    func search(_ request: CatalogSearchRequest) async throws -> CatalogPage
    func detail(for identity: CatalogItemIdentity) async throws -> OnlineCatalogItem
    func categories() async throws -> [CatalogCategory]
    func rankings(_ request: CatalogRankingRequest) async throws -> CatalogPage
    func reviews(_ request: CatalogReviewsRequest) async throws -> CatalogReviewsPage
    func hotReviews(_ request: CatalogHotReviewsRequest) async throws -> CatalogHotReviewsPage
    func playbackAsset(for identity: CatalogItemIdentity) async throws -> CatalogPlaybackAsset
}

/// Optional operations fail closed. A provider must explicitly implement each
/// method and declare its verified capability before the repository will invoke it.
public extension CatalogProvider {
    func browse(_ request: CatalogBrowseRequest) async throws -> CatalogPage {
        throw OnlineCatalogFailure.capabilityUnavailable(.publicBrowsing)
    }

    func search(_ request: CatalogSearchRequest) async throws -> CatalogPage {
        throw OnlineCatalogFailure.capabilityUnavailable(.publicSearch)
    }

    func detail(for identity: CatalogItemIdentity) async throws -> OnlineCatalogItem {
        throw OnlineCatalogFailure.capabilityUnavailable(.detail)
    }

    func categories() async throws -> [CatalogCategory] {
        throw OnlineCatalogFailure.capabilityUnavailable(.categories)
    }

    func rankings(_ request: CatalogRankingRequest) async throws -> CatalogPage {
        throw OnlineCatalogFailure.capabilityUnavailable(.rankings)
    }

    func reviews(_ request: CatalogReviewsRequest) async throws -> CatalogReviewsPage {
        throw OnlineCatalogFailure.capabilityUnavailable(.reviews)
    }

    func hotReviews(_ request: CatalogHotReviewsRequest) async throws -> CatalogHotReviewsPage {
        throw OnlineCatalogFailure.capabilityUnavailable(.reviews)
    }

    func playbackAsset(for identity: CatalogItemIdentity) async throws -> CatalogPlaybackAsset {
        throw OnlineCatalogFailure.capabilityUnavailable(.mediaPlayback)
    }
}
