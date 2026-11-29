import Foundation
import CommonCrypto

/// A deliberately small, read-only adapter for the unofficial App JSON API
/// documented by FlanChanXwO/javdb-cli v0.8.5. It does not expose media,
/// magnets, image search, account mutations, or automatic retries.
public struct JavDBClient {
    public static let defaultBaseURL = URL(string: "https://javdb.com")!

    private let baseURL: URL
    private let session: URLSession
    private let redirectDelegate: JavDBRedirectDelegate?
    private let token: String?
    private let deviceUUID: String
    private static let processDeviceUUID = UUID().uuidString.lowercased()
    private static let maximumResponseBytes = 4 * 1024 * 1024

    /// Supplying a URLSession is intended for deterministic tests. Production
    /// sessions are ephemeral, cookie-free, HTTPS-only, and reject cross-host redirects.
    public init(token: String? = nil) throws {
        try self.init(baseURL: Self.defaultBaseURL, token: token, session: nil, deviceUUID: nil)
    }

    init(baseURL: URL, token: String? = nil, session injectedSession: URLSession? = nil,
         deviceUUID: String? = nil) throws {
        guard baseURL.scheme?.lowercased() == "https", let host = baseURL.host, !host.isEmpty,
              baseURL.user == nil, baseURL.password == nil, baseURL.query == nil, baseURL.fragment == nil else {
            throw JavDBAPIError.invalidConfiguration
        }
        let normalizedToken = token?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let normalizedToken, !Self.validBearerToken(normalizedToken) { throw JavDBAPIError.invalidInput }
        self.baseURL = baseURL
        self.token = normalizedToken
        self.deviceUUID = deviceUUID ?? Self.processDeviceUUID
        if let injectedSession {
            self.session = injectedSession
            self.redirectDelegate = nil
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            configuration.urlCache = nil
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            let delegate = JavDBRedirectDelegate(allowedHost: host.lowercased(), allowedPort: baseURL.port ?? 443)
            self.redirectDelegate = delegate
            self.session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        }
    }

    /// Logs in using a one-shot form request. The caller decides whether to store the returned token.
    /// Passwords are never retained by this client or written to disk.
    public func login(username: String, password: String) async throws -> String {
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !user.isEmpty, user.unicodeScalars.count <= 200,
              !password.isEmpty, password.unicodeScalars.count <= 512,
              !user.contains("\0"), !password.contains("\0") else {
            throw JavDBAPIError.invalidInput
        }
        let data = try await request(method: "POST", path: "/api/v1/sessions",
                                     parameters: ["username": user, "password": password], bearerToken: nil)
        guard let value = Self.string(data["token"]) ?? Self.string(data["access_token"]),
              Self.validBearerToken(value) else {
            throw JavDBAPIError.missingToken
        }
        return value
    }

    /// Verifies a saved bearer token against the profile endpoint.
    public func checkAuth() async throws {
        guard let token else { throw JavDBAPIError.notAuthenticated }
        _ = try await request(method: "GET", path: "/api/v1/users", parameters: [:], bearerToken: token)
    }

    public func search(_ query: String, page: Int = 1, limit: Int = 20,
                       zone: String? = nil, type: String = "movie") async throws -> JavDBSearchPage {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty, term.unicodeScalars.count <= 200, !term.contains("\0"),
              (1...100).contains(page), (1...100).contains(limit),
              ["movie", "actor", "series", "maker", "director", "code", "list"].contains(type) else {
            throw JavDBAPIError.invalidInput
        }
        var parameters = ["q": term, "page": String(page), "limit": String(limit), "type": type]
        if let zone, zone != "all" {
            let zones = ["censored": "0", "uncensored": "1", "western": "2", "fc2": "3"]
            guard let value = zones[zone] else { throw JavDBAPIError.invalidInput }
            parameters["movie_type"] = value
        }
        let data = try await request(method: "GET", path: "/api/v2/search", parameters: parameters, bearerToken: token)
        return JavDBSearchPage(data: data)
    }

    public func movieDetail(id: String) async throws -> JavDBMovie {
        let safeID = try Self.validPathID(id)
        let data = try await request(method: "GET", path: "/api/v4/movies/\(safeID)", parameters: [:], bearerToken: token)
        return JavDBMovie(payload: data["movie"] as? [String: Any] ?? data)
    }

    /// Fetches exactly one page; this adapter never follows later comment pages automatically.
    public func comments(movieID: String, page: Int = 1, limit: Int = 20) async throws -> [JavDBReview] {
        let safeID = try Self.validPathID(movieID)
        guard (1...10000).contains(page), (1...100).contains(limit) else { throw JavDBAPIError.invalidInput }
        let data = try await request(method: "GET", path: "/api/v1/movies/\(safeID)/reviews",
                                     parameters: ["page": String(page), "limit": String(limit)], bearerToken: token)
        let rows = (data["reviews"] as? [Any] ?? []).prefix(limit)
        return rows.enumerated().compactMap { index, item in
            guard let object = item as? [String: Any] else { return nil }
            return JavDBReview(payload: object, fallbackID: "review-\(page)-\(index)")
        }
    }

    public func movieRankings(zone: String? = nil, period: String = "week") async throws -> JavDBSearchPage {
        let periods = ["day": "daily", "week": "weekly", "month": "monthly"]
        guard let apiPeriod = periods[period] else { throw JavDBAPIError.invalidInput }
        var parameters = ["period": apiPeriod]
        if let zone, zone != "all" {
            let zones = ["censored": "0", "uncensored": "1", "western": "2", "fc2": "3"]
            guard let value = zones[zone] else { throw JavDBAPIError.invalidInput }
            parameters["type"] = value
        }
        let data = try await request(method: "GET", path: "/api/v1/rankings", parameters: parameters, bearerToken: token)
        return JavDBSearchPage(data: data)
    }

    public func actorRankings(period: String = "week") async throws -> JavDBSearchPage {
        let periods = ["day": "daily", "week": "weekly", "month": "monthly"]
        guard let apiPeriod = periods[period] else { throw JavDBAPIError.invalidInput }
        let data = try await request(method: "GET", path: "/api/v1/rankings/actors",
                                     parameters: ["type": apiPeriod], bearerToken: token)
        return JavDBSearchPage(data: data)
    }

    private func request(method: String, path: String, parameters extra: [String: String],
                         bearerToken: String?) async throws -> [String: Any] {
        var parameters = [
            "app_channel": "official",
            "app_version": "1.9.28",
            "app_version_number": "10928",
            "platform": "android",
            "system_version": "13",
            "device_model": "Pixel 6",
            "device_name": "Pixel",
            "device_uuid": deviceUUID
        ]
        for (key, value) in extra where !value.isEmpty { parameters[key] = value }

        guard path.hasPrefix("/api/"), !path.contains("..") else { throw JavDBAPIError.invalidInput }
        let endpoint = baseURL.appending(path: String(path.dropFirst()))
        var request: URLRequest
        if method == "GET" {
            guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
                throw JavDBAPIError.invalidConfiguration
            }
            components.queryItems = parameters.keys.sorted().map { URLQueryItem(name: $0, value: parameters[$0]) }
            guard let url = components.url else { throw JavDBAPIError.invalidConfiguration }
            request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        } else {
            request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
            request.httpMethod = method
            request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
            var form = URLComponents()
            form.queryItems = parameters.keys.sorted().map { URLQueryItem(name: $0, value: parameters[$0]) }
            request.httpBody = form.percentEncodedQuery?.data(using: .utf8)
        }
        request.httpMethod = method
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.signature(timestamp: Int64(Date().timeIntervalSince1970)), forHTTPHeaderField: "jdsignature")
        if let bearerToken, !bearerToken.isEmpty {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }

        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await session.bytes(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw JavDBAPIError.network
        }
        guard let http = response as? HTTPURLResponse else { throw JavDBAPIError.invalidResponse }
        guard Self.sameOrigin(http.url, as: baseURL) else {
            throw JavDBAPIError.unsafeRedirect
        }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 || http.statusCode == 403 { throw JavDBAPIError.notAuthenticated }
            throw JavDBAPIError.httpStatus(http.statusCode)
        }
        var data = Data()
        do {
            for try await byte in bytes {
                guard data.count < Self.maximumResponseBytes else { throw JavDBAPIError.responseTooLarge }
                data.append(byte)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as JavDBAPIError {
            throw error
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw JavDBAPIError.network
        }
        guard let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw JavDBAPIError.invalidResponse
        }
        let action = Self.string(envelope["action"])
        guard Self.truthy(envelope["success"]) else {
            if ["JWTVerificationError", "Unauthorized", "LoginRequired", "TokenInvalid", "TokenExpired"].contains(action ?? "") {
                throw JavDBAPIError.notAuthenticated
            }
            throw JavDBAPIError.apiRejected(action: action)
        }
        guard let payload = envelope["data"] as? [String: Any] else { return [:] }
        return payload
    }

    private static let userAgent = "Dart/3.4 (dart:io)"
    private static let signaturePrefix = "71cf27bb3c0bcdf207b64abecddc970098c7421ee7203b9cdae54478478a199e7d5a6e1a57691123c1a931c057842fb73ba3b3c83bcd69c17ccf174081e3d8aa"
    private static let signatureSuffix = "lpw6vgqzsp"

    private static func validBearerToken(_ value: String) -> Bool {
        value.range(of: "^[A-Za-z0-9._~+/-]+={0,2}$", options: .regularExpression) != nil
            && value.utf8.count <= 8192
    }

    private static func sameOrigin(_ candidate: URL?, as expected: URL) -> Bool {
        guard let candidate, candidate.scheme?.lowercased() == "https",
              candidate.host?.lowercased() == expected.host?.lowercased() else { return false }
        return (candidate.port ?? 443) == (expected.port ?? 443)
    }

    static func signature(timestamp: Int64) -> String {
        let text = Data("\(timestamp)\(signaturePrefix)".utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        text.withUnsafeBytes { buffer in
            _ = CC_MD5(buffer.baseAddress, CC_LONG(text.count), &digest)
        }
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "\(timestamp).\(signatureSuffix).\(hex)"
    }

    private static func truthy(_ value: Any?) -> Bool {
        guard let value else { return false }
        if let value = value as? Bool { return value }
        if let value = value as? NSNumber { return value.doubleValue != 0 }
        if let value = value as? String { return value == "1" || value.caseInsensitiveCompare("true") == .orderedSame }
        return true
    }

    private static func string(_ value: Any?) -> String? {
        guard let value else { return nil }
        if let value = value as? String { return value }
        if let value = value as? NSNumber { return value.stringValue }
        return nil
    }

    private static func validPathID(_ value: String) throws -> String {
        guard (1...160).contains(value.utf8.count),
              value.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            throw JavDBAPIError.invalidInput
        }
        return value
    }
}

public enum JavDBAPIError: Error, Equatable, LocalizedError {
    case invalidConfiguration
    case invalidInput
    case network
    case invalidResponse
    case unsafeRedirect
    case httpStatus(Int)
    case apiRejected(action: String?)
    case notAuthenticated
    case missingToken
    case responseTooLarge

    public var errorDescription: String? {
        switch self {
        case .invalidConfiguration: return "连接配置无效。"
        case .invalidInput: return "输入内容无效或超出长度限制。"
        case .network: return "连接 JavDB 失败，请检查网络后重试。"
        case .invalidResponse: return "服务返回了无法识别的响应。"
        case .unsafeRedirect: return "请求被重定向到非当前站点，已阻止。"
        case .httpStatus: return "服务暂时不可用，请稍后重试。"
        case .apiRejected: return "服务拒绝了本次请求。"
        case .notAuthenticated: return "登录凭证无效或已过期，请重新登录。"
        case .missingToken: return "登录响应中没有可用凭证。"
        case .responseTooLarge: return "服务响应超过本机安全读取上限。"
        }
    }
}

public struct JavDBSearchPage: Equatable {
    public let movies: [JavDBMovie]
    public let actors: [JavDBMovie]

    fileprivate init(data: [String: Any]) {
        movies = (data["movies"] as? [Any] ?? []).prefix(100)
            .compactMap { $0 as? [String: Any] }.map(JavDBMovie.init(payload:)).filter { !$0.id.isEmpty }
        actors = (data["actors"] as? [Any] ?? []).prefix(100)
            .compactMap { $0 as? [String: Any] }.map(JavDBMovie.init(payload:)).filter { !$0.id.isEmpty }
    }
}

public struct JavDBMovie: Identifiable, Equatable {
    public let id: String
    public let code: String
    public let title: String
    public let releaseDate: String?
    public let score: String?
    public let cast: [String]
    public let summary: String?

    fileprivate init(payload: [String: Any]) {
        let remoteID = Self.first(payload, ["id", "movie_id", "uuid"], limit: 160)
        code = Self.first(payload, ["number", "video_code", "code", "serial", "dvd_id"], limit: 200) ?? ""
        id = [remoteID, Self.first(payload, ["number", "video_code", "code", "serial", "dvd_id"], limit: 160)]
            .compactMap { $0 }.first(where: Self.isStablePathID) ?? ""
        title = Self.first(payload, ["title", "name"]) ?? (code.isEmpty ? "未命名条目" : code)
        releaseDate = Self.first(payload, ["release_date", "released_at", "date"], limit: 80)
        score = Self.first(payload, ["score", "rating"], limit: 40)
        summary = Self.first(payload, ["description", "summary", "plot"], limit: 2000)
        let rawCast = payload["actors"] ?? payload["actor_names"] ?? payload["stars"]
        cast = (rawCast as? [Any] ?? []).compactMap { item in
            if let text = item as? String { return Self.bounded(text, limit: 120) }
            guard let object = item as? [String: Any] else { return nil }
            return Self.first(object, ["name", "title", "actor_name"], limit: 120)
        }
    }

    fileprivate static func firstReviewString(_ object: [String: Any], _ keys: [String], limit: Int = 500) -> String? {
        for key in keys {
            if let text = object[key] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return bounded(text, limit: limit)
            }
            if let number = object[key] as? NSNumber {
                let formatter = NumberFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.numberStyle = .decimal
                formatter.maximumSignificantDigits = 15
                return bounded(formatter.string(from: number) ?? number.stringValue, limit: limit)
            }
        }
        return nil
    }

    private static func first(_ object: [String: Any], _ keys: [String], limit: Int = 500) -> String? {
        firstReviewString(object, keys, limit: limit)
    }

    private static func bounded(_ value: String, limit: Int) -> String {
        String(value.unicodeScalars.prefix(limit).map { Character($0) })
    }

    private static func isStablePathID(_ value: String) -> Bool {
        (1...160).contains(value.utf8.count)
            && value.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil
    }
}

public struct JavDBReview: Identifiable, Equatable {
    public let id: String
    public let author: String
    public let content: String
    public let score: String?
    public let date: String?

    fileprivate init(payload: [String: Any], fallbackID: String? = nil) {
        author = JavDBMovie.firstReviewString(payload, ["username", "user_name", "name", "author"], limit: 120) ?? "匿名用户"
        content = JavDBMovie.firstReviewString(payload, ["content", "body", "review", "comment"], limit: 4000) ?? ""
        score = JavDBMovie.firstReviewString(payload, ["score", "rating"], limit: 40)
        date = JavDBMovie.firstReviewString(payload, ["created_at", "date", "updated_at"], limit: 80)
        id = JavDBMovie.firstReviewString(payload, ["id", "review_id"], limit: 160)
            ?? fallbackID
            ?? [author, date ?? "", content].joined(separator: "|")
    }
}

private final class JavDBRedirectDelegate: NSObject, URLSessionTaskDelegate {
    private let allowedHost: String
    private let allowedPort: Int
    init(allowedHost: String, allowedPort: Int) {
        self.allowedHost = allowedHost
        self.allowedPort = allowedPort
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        guard request.url?.scheme?.lowercased() == "https",
              request.url?.host?.lowercased() == allowedHost,
              (request.url?.port ?? 443) == allowedPort else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}
