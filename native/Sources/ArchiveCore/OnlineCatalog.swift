import Foundation

public enum CatalogCapability: String, CaseIterable, Hashable, Sendable {
    case publicBrowsing
    case publicSearch
    case detail
    case categories
    case rankings
    case reviews
    case accountAuthorization
    case mediaPlayback
}

public enum CatalogCapabilityAvailability: String, Equatable, Sendable {
    case availableToGuests
    case requiresAuthorization
    case unsupported
    case unverified
}

public enum CatalogPermissionStatus: String, Equatable, Sendable {
    case permitted
    case prohibited
    case unverified
}

/// Cache permission is deliberately separate from request permission. This version
/// supports memory-only cache; it never writes online results to SQLite or backups.
public enum CatalogCachePermission: Equatable, Sendable {
    case prohibited
    case unverified
    case permittedInMemory(maxAgeSeconds: Int)
}

public struct CatalogSourcePermissions: Equatable, Sendable {
    public let networkRequests: CatalogPermissionStatus
    public let metadataDisplay: CatalogPermissionStatus
    public let privateSave: CatalogPermissionStatus
    public let cache: CatalogCachePermission
    public let mediaPlayback: CatalogPermissionStatus
    public let browsingHistory: CatalogPermissionStatus

    public init(networkRequests: CatalogPermissionStatus = .unverified,
                metadataDisplay: CatalogPermissionStatus = .unverified,
                privateSave: CatalogPermissionStatus = .unverified,
                cache: CatalogCachePermission = .unverified,
                mediaPlayback: CatalogPermissionStatus = .unverified,
                browsingHistory: CatalogPermissionStatus = .unverified) {
        self.networkRequests = networkRequests
        self.metadataDisplay = metadataDisplay
        self.privateSave = privateSave
        self.cache = cache
        self.mediaPlayback = mediaPlayback
        self.browsingHistory = browsingHistory
    }

    public static let unverified = CatalogSourcePermissions()
}

public struct CatalogProviderDescriptor: Equatable, Sendable {
    public let identifier: String
    public let displayName: String
    public let capabilities: [CatalogCapability: CatalogCapabilityAvailability]
    public let permissions: CatalogSourcePermissions

    public init(identifier: String, displayName: String,
                capabilities: [CatalogCapability: CatalogCapabilityAvailability] = [:],
                permissions: CatalogSourcePermissions = .unverified) {
        self.identifier = identifier
        self.displayName = displayName
        self.capabilities = capabilities
        self.permissions = permissions
    }

    public func availability(of capability: CatalogCapability) -> CatalogCapabilityAvailability {
        capabilities[capability] ?? .unverified
    }
}

public struct CatalogItemIdentity: Equatable, Hashable, Sendable {
    public let sourceID: String
    public let value: String

    public init(sourceID: String, value: String) throws {
        guard sourceID.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$", options: .regularExpression) != nil,
              value.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,159}$", options: .regularExpression) != nil else {
            throw OnlineCatalogFailure.invalidResponse
        }
        self.sourceID = sourceID
        self.value = value
    }
}

public struct OnlineCatalogItem: Equatable, Identifiable, Sendable {
    public let identity: CatalogItemIdentity
    public let title: String
    public let code: String?
    public let releaseDate: String?
    public let durationSeconds: Int?
    public let score: String?
    public let makers: [String]
    public let series: [String]
    public let categories: [String]
    public let cast: [String]
    public let summary: String?

    public var id: CatalogItemIdentity { identity }

    public init(identity: CatalogItemIdentity, title: String, code: String? = nil,
                releaseDate: String? = nil, durationSeconds: Int? = nil, score: String? = nil,
                makers: [String] = [], series: [String] = [], categories: [String] = [],
                cast: [String] = [], summary: String? = nil) throws {
        guard Self.isValid(title, maximum: 500, allowsEmpty: false),
              Self.isValid(code, maximum: 200),
              Self.isValid(releaseDate, maximum: 80),
              Self.isValid(score, maximum: 40),
              Self.isValid(summary, maximum: 4_000),
              durationSeconds.map({ (0...86_400).contains($0) }) ?? true,
              Self.isValidList(makers), Self.isValidList(series),
              Self.isValidList(categories), Self.isValidList(cast) else {
            throw OnlineCatalogFailure.invalidResponse
        }
        self.identity = identity
        self.title = title
        self.code = code
        self.releaseDate = releaseDate
        self.durationSeconds = durationSeconds
        self.score = score
        self.makers = makers
        self.series = series
        self.categories = categories
        self.cast = cast
        self.summary = summary
    }

    private static func isValid(_ value: String?, maximum: Int, allowsEmpty: Bool = true) -> Bool {
        guard let value else { return true }
        return value.unicodeScalars.count <= maximum && !value.contains("\0") &&
            (allowsEmpty || !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private static func isValidList(_ values: [String]) -> Bool {
        values.count <= 40 && values.allSatisfy {
            $0.unicodeScalars.count <= 160 && !$0.contains("\0") &&
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}

public struct CatalogCategory: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) throws {
        guard id.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,119}$", options: .regularExpression) != nil,
              (1...160).contains(name.unicodeScalars.count), !name.contains("\0"),
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OnlineCatalogFailure.invalidResponse
        }
        self.id = id
        self.name = name
    }
}

public struct CatalogPage: Equatable, Sendable {
    public let items: [OnlineCatalogItem]
    public let page: Int
    public let nextPage: Int?

    public init(items: [OnlineCatalogItem], page: Int, nextPage: Int? = nil) throws {
        guard (1...10_000).contains(page), items.count <= 100,
              nextPage.map({ $0 > page && $0 <= 10_000 }) ?? true else {
            throw OnlineCatalogFailure.invalidResponse
        }
        var identities = Set<CatalogItemIdentity>()
        self.items = items.filter { identities.insert($0.identity).inserted }
        self.page = page
        self.nextPage = nextPage
    }
}

public struct CatalogBrowseRequest: Equatable, Hashable, Sendable {
    public enum Feed: String, Hashable, Sendable {
        case recent
        case recommended
    }

    public let feed: Feed
    public let page: Int
    public let pageSize: Int
    public let categoryID: String?

    public init(feed: Feed = .recommended, page: Int = 1, pageSize: Int = 24,
                categoryID: String? = nil) throws {
        guard (1...10_000).contains(page), (1...100).contains(pageSize),
              categoryID.map({ $0.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,119}$", options: .regularExpression) != nil }) ?? true else {
            throw OnlineCatalogFailure.invalidRequest
        }
        self.feed = feed
        self.page = page
        self.pageSize = pageSize
        self.categoryID = categoryID
    }
}

public struct CatalogSearchRequest: Equatable, Hashable, Sendable {
    public let query: String
    public let page: Int
    public let pageSize: Int
    public let categoryID: String?

    public init(query: String, page: Int = 1, pageSize: Int = 24, categoryID: String? = nil) throws {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty, normalized.unicodeScalars.count <= 200, !normalized.contains("\0"),
              (1...10_000).contains(page), (1...100).contains(pageSize),
              categoryID.map({ $0.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,119}$", options: .regularExpression) != nil }) ?? true else {
            throw OnlineCatalogFailure.invalidRequest
        }
        self.query = normalized
        self.page = page
        self.pageSize = pageSize
        self.categoryID = categoryID
    }
}

public enum CatalogRankingPeriod: String, CaseIterable, Hashable, Sendable {
    case daily
    case weekly
    case monthly
    case quarterly
    case yearly
    case allTime
}

public struct CatalogRankingRequest: Equatable, Hashable, Sendable {
    public let period: CatalogRankingPeriod
    public let page: Int
    public let pageSize: Int
    public let categoryID: String?

    public init(period: CatalogRankingPeriod = .weekly, page: Int = 1, pageSize: Int = 24,
                categoryID: String? = nil) throws {
        guard (1...10_000).contains(page), (1...100).contains(pageSize),
              categoryID.map({ $0.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,119}$", options: .regularExpression) != nil }) ?? true else {
            throw OnlineCatalogFailure.invalidRequest
        }
        self.period = period
        self.page = page
        self.pageSize = pageSize
        self.categoryID = categoryID
    }
}

public struct CatalogReviewsRequest: Equatable, Hashable, Sendable {
    public let identity: CatalogItemIdentity
    public let page: Int
    public let pageSize: Int

    public init(identity: CatalogItemIdentity, page: Int = 1, pageSize: Int = 20) throws {
        guard (1...10_000).contains(page), (1...100).contains(pageSize) else {
            throw OnlineCatalogFailure.invalidRequest
        }
        self.identity = identity
        self.page = page
        self.pageSize = pageSize
    }
}

public struct CatalogReview: Equatable, Identifiable, Sendable {
    public let id: String
    public let author: String
    public let content: String
    public let score: String?
    public let publishedAt: String?

    public init(id: String, author: String, content: String, score: String? = nil,
                publishedAt: String? = nil) throws {
        guard id.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,159}$", options: .regularExpression) != nil,
              (1...160).contains(author.unicodeScalars.count), !author.contains("\0"),
              content.unicodeScalars.count <= 4_000, !content.contains("\0"),
              score.map({ $0.unicodeScalars.count <= 40 && !$0.contains("\0") }) ?? true,
              publishedAt.map({ $0.unicodeScalars.count <= 80 && !$0.contains("\0") }) ?? true else {
            throw OnlineCatalogFailure.invalidResponse
        }
        self.id = id
        self.author = author
        self.content = content
        self.score = score
        self.publishedAt = publishedAt
    }
}

public struct CatalogReviewsPage: Equatable, Sendable {
    public let identity: CatalogItemIdentity
    public let reviews: [CatalogReview]
    public let page: Int
    public let nextPage: Int?

    public init(identity: CatalogItemIdentity, reviews: [CatalogReview], page: Int, nextPage: Int? = nil) throws {
        guard (1...10_000).contains(page), reviews.count <= 100,
              nextPage.map({ $0 > page && $0 <= 10_000 }) ?? true else {
            throw OnlineCatalogFailure.invalidResponse
        }
        self.identity = identity
        self.reviews = reviews
        self.page = page
        self.nextPage = nextPage
    }
}

public struct CatalogHotReviewsRequest: Equatable, Hashable, Sendable {
    public let period: CatalogRankingPeriod
    public let page: Int
    public let pageSize: Int

    public init(period: CatalogRankingPeriod = .weekly, page: Int = 1, pageSize: Int = 20) throws {
        guard (1...10_000).contains(page), (1...100).contains(pageSize) else {
            throw OnlineCatalogFailure.invalidRequest
        }
        self.period = period
        self.page = page
        self.pageSize = pageSize
    }
}

public struct CatalogHotReview: Equatable, Identifiable, Sendable {
    public let itemIdentity: CatalogItemIdentity
    public let itemTitle: String
    public let review: CatalogReview

    public var id: String { "\(itemIdentity.sourceID):\(itemIdentity.value):\(review.id)" }

    public init(itemIdentity: CatalogItemIdentity, itemTitle: String, review: CatalogReview) throws {
        guard (1...500).contains(itemTitle.unicodeScalars.count), !itemTitle.contains("\0"),
              !itemTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OnlineCatalogFailure.invalidResponse
        }
        self.itemIdentity = itemIdentity
        self.itemTitle = itemTitle
        self.review = review
    }
}

public struct CatalogHotReviewsPage: Equatable, Sendable {
    public let reviews: [CatalogHotReview]
    public let page: Int
    public let nextPage: Int?

    public init(reviews: [CatalogHotReview], page: Int, nextPage: Int? = nil) throws {
        guard (1...10_000).contains(page), reviews.count <= 100,
              nextPage.map({ $0 > page && $0 <= 10_000 }) ?? true else {
            throw OnlineCatalogFailure.invalidResponse
        }
        var seen = Set<String>()
        self.reviews = reviews.filter { seen.insert($0.id).inserted }
        self.page = page
        self.nextPage = nextPage
    }
}

/// An upstream-issued URL is accepted only over HTTPS. The provider and descriptor
/// remain responsible for proving that playback is licensed and allowed.
public struct CatalogPlaybackAsset: Equatable, Sendable {
    public let identity: CatalogItemIdentity
    public let url: URL
    public let contentType: String?

    public init(identity: CatalogItemIdentity, url: URL, contentType: String? = nil) throws {
        guard url.scheme?.lowercased() == "https", url.host != nil,
              url.user == nil, url.password == nil, url.fragment == nil,
              contentType.map({ $0.unicodeScalars.count <= 120 && !$0.contains("\r") && !$0.contains("\n") }) ?? true else {
            throw OnlineCatalogFailure.invalidResponse
        }
        self.identity = identity
        self.url = url
        self.contentType = contentType
    }
}

public enum OnlineCatalogFailure: Error, Equatable, LocalizedError, Sendable {
    case noProvider
    case sourceSelectionRequired
    case capabilityUnavailable(CatalogCapability)
    case capabilityNotVerified(CatalogCapability)
    case permissionDenied
    case permissionNotVerified
    case authenticationRequired(CatalogCapability)
    case invalidRequest
    case invalidResponse
    case network
    case rateLimited

    public var errorDescription: String? {
        switch self {
        case .noProvider: return "当前没有已核验且可用的数据来源。"
        case .sourceSelectionRequired: return "请选择一个数据来源。"
        case .capabilityUnavailable: return "当前数据来源不支持此功能。"
        case .capabilityNotVerified: return "此数据来源的功能尚未核实。"
        case .permissionDenied: return "数据来源未允许此项访问。"
        case .permissionNotVerified: return "数据来源的访问许可尚未核实。"
        case .authenticationRequired: return "此操作需要数据来源授权。"
        case .invalidRequest: return "查询内容无效或超出允许范围。"
        case .invalidResponse: return "数据来源返回了无法识别的数据。"
        case .network: return "网络请求失败，请检查连接后重试。"
        case .rateLimited: return "数据来源暂时限制了请求频率，请稍后再试。"
        }
    }
}

public enum CatalogDataOrigin: Equatable, Sendable {
    case live
    case memoryCache
}

public struct CatalogRepositoryResult<Value: Sendable>: Sendable {
    public let value: Value
    public let origin: CatalogDataOrigin

    public init(value: Value, origin: CatalogDataOrigin) {
        self.value = value
        self.origin = origin
    }
}

public enum CatalogRequestState<Value: Sendable>: Sendable {
    case idle
    case loading
    case success(CatalogRepositoryResult<Value>)
    case failure(OnlineCatalogFailure)
}
