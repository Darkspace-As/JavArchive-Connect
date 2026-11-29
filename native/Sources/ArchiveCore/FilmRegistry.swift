import Foundation

/// Fixed public historical film collection; no arbitrary provider URLs or credentials.
public struct OnlineFilm: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let date: String?
    public let summary: String?
    public let contributors: [String]
    public let thumbnail: URL?
    public var sourceURL: URL { URL(string:"https://www.loc.gov/item/\(id)/")! }
}

public struct FilmPage: Sendable {
    public let films: [OnlineFilm]
    public let hasMore: Bool
}

public enum FilmServiceError: Error, Equatable {
    case invalidQuery, unavailable, invalidResponse, rateLimited, busy
}

public actor FilmRegistry {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    public static let collection = "https://www.loc.gov/collections/selections-from-the-national-film-registry/"
    private let transport: Transport
    private let interval: TimeInterval
    private var nextAllowed = Date.distantPast
    private var active = false
    private var cache: [String:(Date,FilmPage)] = [:]

    public init(transport: Transport? = nil, minimumInterval: TimeInterval = 4) {
        self.transport = transport ?? { request in
            try await RegistryHTTP.get(request,limit:2_000_000)
        }
        self.interval = max(0,minimumInterval)
    }

    public func page(query: String = "", number: Int = 1, refresh: Bool = false) async throws -> FilmPage {
        let term = query.trimmingCharacters(in:.whitespacesAndNewlines)
        guard term.unicodeScalars.count <= 120, !term.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              (1...30).contains(number) else { throw FilmServiceError.invalidQuery }
        let key = "\(number):\(term)"
        if !refresh, let hit = cache[key], Date().timeIntervalSince(hit.0) < 300 { return hit.1 }
        guard !active else { throw FilmServiceError.busy }
        active = true
        defer { active = false }
        let wait = nextAllowed.timeIntervalSinceNow
        if wait > 10 { throw FilmServiceError.rateLimited }
        if wait > 0 { try await Task.sleep(nanoseconds:UInt64(wait * 1_000_000_000)) }
        try Task.checkCancellation()
        nextAllowed = Date().addingTimeInterval(interval)
        var parts = URLComponents(string:Self.collection)!
        parts.queryItems = [URLQueryItem(name:"fo",value:"json"), URLQueryItem(name:"c",value:"18"),
                            URLQueryItem(name:"sp",value:String(number))]
        if !term.isEmpty { parts.queryItems?.append(URLQueryItem(name:"q",value:term)) }
        guard let url = parts.url else { throw FilmServiceError.invalidQuery }
        var request = URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:20)
        request.setValue("application/json",forHTTPHeaderField:"Accept")
        let (data,response) = try await transport(request)
        try Task.checkCancellation()
        if response.statusCode == 429 || response.statusCode == 403 {
            nextAllowed = Date().addingTimeInterval(3600)
            throw FilmServiceError.rateLimited
        }
        guard response.statusCode == 200, response.url == url, data.count <= 2_000_000 else { throw FilmServiceError.unavailable }
        guard response.value(forHTTPHeaderField:"Content-Type")?.lowercased().contains("json") == true else {
            nextAllowed = Date().addingTimeInterval(3600)
            throw FilmServiceError.invalidResponse
        }
        let decoded = try Self.decode(data,number:number)
        if cache.count >= 12 { cache.removeAll() }
        cache[key] = (Date(),decoded)
        return decoded
    }

    public func cached(query:String,number:Int) -> FilmPage? {
        let key = "\(number):\(query.trimmingCharacters(in:.whitespacesAndNewlines))"
        return cache[key]?.1
    }

    private struct Envelope: Decodable {
        let results: [Row]
        let pagination: Pagination?
    }
    private struct Pagination: Decodable {
        let total: Int?
    }
    private struct Row: Decodable {
        let id: String?
        let url: String?
        let title: String?
        let date: String?
        let description: [String]?
        let contributor: [String]?
        let image_url: [String]?
        let access_restricted: Bool?
        let original_format: [String]?
    }
    static func decode(_ bytes:Data,number:Int) throws -> FilmPage {
        let response: Envelope
        do { response = try JSONDecoder().decode(Envelope.self,from:bytes) }
        catch { throw FilmServiceError.invalidResponse }
        guard response.results.count <= 18 else { throw FilmServiceError.invalidResponse }
        var seen = Set<String>()
        let rows = response.results.compactMap { row -> OnlineFilm? in
            guard row.access_restricted != true,
                  let raw = row.id ?? row.url,
                  let parts = URLComponents(string:raw), ["http","https"].contains(parts.scheme ?? ""),
                  parts.host == "www.loc.gov", parts.user == nil, parts.password == nil, parts.port == nil,
                  parts.query == nil, parts.fragment == nil else { return nil }
            let path = parts.path.split(separator:"/")
            guard path.count == 2, path[0] == "item" else { return nil }
            let id = String(path[1])
            guard id.range(of:"^[A-Za-z0-9_-]{1,80}$",options:.regularExpression) != nil,
                  let title = row.title?.trimmingCharacters(in:.whitespacesAndNewlines), !title.isEmpty,
                  seen.insert(id).inserted else { return nil }
            let summary = row.description?.joined(separator:"\n")
            return OnlineFilm(id:id,title:String(title.prefix(500)),date:row.date.map { String($0.prefix(100)) },
                summary:summary.map { String($0.prefix(2000)) },contributors:Array((row.contributor ?? []).prefix(12)).map { String($0.prefix(200)) },
                thumbnail:(row.image_url ?? []).compactMap(Self.safeImage).first)
        }
        let more = number < 30 && (response.pagination?.total.map { $0 > number * 18 } ?? (response.results.count == 18))
        return FilmPage(films:rows,hasMore:more)
    }

    public nonisolated static func safeImage(_ raw:String) -> URL? {
        let normalized = raw.hasPrefix("//") ? "https:"+raw : raw
        guard let parts = URLComponents(string:normalized), parts.scheme == "https",
              ["tile.loc.gov","cdn.loc.gov"].contains(parts.host ?? ""),
              parts.user == nil, parts.password == nil, parts.port == nil, parts.fragment == nil,
              parts.path.hasPrefix("/service/") || parts.path.hasPrefix("/storage-services/") else { return nil }
        return parts.url
    }

    public nonisolated static func thumbnailData(_ url:URL) async throws -> Data {
        guard safeImage(url.absoluteString) == url else { throw FilmServiceError.invalidResponse }
        let (data,response) = try await RegistryHTTP.get(URLRequest(url:url,timeoutInterval:15),limit:3_000_000)
        guard response.statusCode == 200, response.url == url,
              let mime = response.mimeType, ["image/jpeg","image/png","image/gif","image/webp"].contains(mime) else {
            throw FilmServiceError.invalidResponse
        }
        return data
    }
}

private final class RegistryNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session:URLSession, task:URLSessionTask, willPerformHTTPRedirection response:HTTPURLResponse,
                    newRequest request:URLRequest, completionHandler:@escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
private enum RegistryHTTP {
    static func get(_ request:URLRequest,limit:Int) async throws -> (Data,HTTPURLResponse) {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 30
        let session = URLSession(configuration:config,delegate:RegistryNoRedirect(),delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        let (bytes,response) = try await session.bytes(for:request)
        guard let http = response as? HTTPURLResponse,
              response.expectedContentLength <= Int64(limit) else { throw FilmServiceError.invalidResponse }
        // Status errors are handled by the caller, without consuming their bodies.
        guard http.statusCode == 200 else { return (Data(),http) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw FilmServiceError.invalidResponse }
            data.append(byte)
        }
        return (data,http)
    }
}
