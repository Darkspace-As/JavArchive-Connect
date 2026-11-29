import Foundation
import XCTest
@testable import ArchiveCore

final class JavDBClientTests: XCTestCase {
    func testSignatureMatchesPinnedProtocolVector() {
        XCTAssertEqual(
            JavDBClient.signature(timestamp: 1_700_000_000),
            "1700000000.lpw6vgqzsp.dacaffcd8b4e1b35c2752f065e906f3a"
        )
    }

    func testLoginUsesOneShotFormAndReturnsToken() async throws {
        MockJavDBURLProtocol.install { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/api/v1/sessions")
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            XCTAssertNotNil(request.value(forHTTPHeaderField: "jdsignature"))
            let body = self.formParameters(request)
            XCTAssertEqual(body["username"], "fixture-user")
            XCTAssertEqual(body["password"], "fixture-password")
            return (#"{"success":true,"data":{"token":"fixture-token"}}"#, 200)
        }
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, session: makeSession())
        let token = try await client.login(username: "fixture-user", password: "fixture-password")
        XCTAssertEqual(token, "fixture-token")
    }

    func testSearchBuildsSignedQueryAndToleratesNumericFields() async throws {
        MockJavDBURLProtocol.install { request in
            XCTAssertEqual(request.url?.path, "/api/v2/search")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fixture-token")
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            XCTAssertTrue(items.contains(URLQueryItem(name: "q", value: "ABC-1")))
            XCTAssertTrue(items.contains(URLQueryItem(name: "page", value: "2")))
            XCTAssertTrue(items.contains(URLQueryItem(name: "movie_type", value: "1")))
            return (#"{"success":1,"data":{"movies":[{"id":"m-1","number":"ABC-1","title":"Synthetic title","score":8.7,"actors":[{"name":"Fixture Actor"}]}]}}"#, 200)
        }
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, token: "fixture-token", session: makeSession())
        let page = try await client.search("ABC-1", page: 2, zone: "uncensored")
        XCTAssertEqual(page.movies.count, 1)
        XCTAssertEqual(page.movies[0].id, "m-1")
        XCTAssertEqual(page.movies[0].code, "ABC-1")
        XCTAssertEqual(page.movies[0].score, "8.7")
        XCTAssertEqual(page.movies[0].cast, ["Fixture Actor"])
    }

    func testDetailAndSinglePageCommentsUseExpectedRoutes() async throws {
        MockJavDBURLProtocol.install { request in
            if request.url?.path == "/api/v4/movies/m-2" {
                return (#"{"success":"true","data":{"movie":{"id":"m-2","title":"Synthetic detail","release_date":"2025-01-01"}}}"#, 200)
            }
            if request.url?.path == "/api/v1/movies/m-2/reviews" {
                let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
                XCTAssertTrue(items.contains(URLQueryItem(name: "page", value: "1")))
                XCTAssertTrue(items.contains(URLQueryItem(name: "limit", value: "20")))
                return (#"{"success":true,"data":{"reviews":[{"id":"r-1","user_name":"Fixture","content":"Synthetic review"},null]}}"#, 200)
            }
            return (#"{"success":false,"action":"Unexpected"}"#, 404)
        }
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, token: "fixture-token", session: makeSession())
        let detail = try await client.movieDetail(id: "m-2")
        XCTAssertEqual(detail.title, "Synthetic detail")
        XCTAssertEqual(detail.releaseDate, "2025-01-01")
        let reviews = try await client.comments(movieID: "m-2")
        XCTAssertEqual(reviews.count, 1)
        XCTAssertEqual(reviews[0].author, "Fixture")
        XCTAssertEqual(reviews[0].content, "Synthetic review")
    }

    func testExpiredTokenIsReportedWithoutLeakingPayload() async throws {
        MockJavDBURLProtocol.install { _ in
            (#"{"success":0,"action":"TokenExpired","message":"do not expose raw response"}"#, 200)
        }
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, token: "fixture-token", session: makeSession())
        do {
            try await client.checkAuth()
            XCTFail("expected authentication failure")
        } catch {
            XCTAssertEqual(error as? JavDBAPIError, .notAuthenticated)
            XCTAssertFalse(error.localizedDescription.contains("do not expose"))
        }
    }

    func testOfflineTransportMapsToNetworkFailure() async throws {
        MockJavDBURLProtocol.installFailure(URLError(.notConnectedToInternet))
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, session: makeSession())

        do {
            _ = try await client.search("SYNTH-1")
            XCTFail("expected network failure")
        } catch {
            XCTAssertEqual(error as? JavDBAPIError, .network)
        }
    }

    func testHTTPFailuresAreClassifiedWithoutLeakingResponseBody() async throws {
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, token: "fixture-token", session: makeSession())
        for status in [401, 403, 404, 429, 500] {
            MockJavDBURLProtocol.install { _ in ("{\"message\":\"private-response-canary\"}", status) }
            do {
                try await client.checkAuth()
                XCTFail("expected HTTP failure for status \(status)")
            } catch {
                let expected: JavDBAPIError = status == 401 || status == 403 ? .notAuthenticated : .httpStatus(status)
                XCTAssertEqual(error as? JavDBAPIError, expected)
                XCTAssertFalse(error.localizedDescription.contains("private-response-canary"))
            }
        }
    }

    func testMalformedJSONMapsToInvalidResponse() async throws {
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, session: makeSession())
        for body in ["not-json", "[]"] {
            MockJavDBURLProtocol.install { _ in (body, 200) }
            do {
                _ = try await client.search("SYNTH-1")
                XCTFail("expected invalid response for fixture: \(body)")
            } catch {
                XCTAssertEqual(error as? JavDBAPIError, .invalidResponse)
            }
        }
    }

    func testOversizedResponseIsRejected() async throws {
        let oversizedBody = String(repeating: "x", count: 4 * 1024 * 1024 + 1)
        MockJavDBURLProtocol.install { _ in (oversizedBody, 200) }
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, session: makeSession())

        do {
            _ = try await client.search("SYNTH-1")
            XCTFail("expected response-size failure")
        } catch {
            XCTAssertEqual(error as? JavDBAPIError, .responseTooLarge)
        }
    }

    func testRejectsPathInjectionAndUnlistedZoneBeforeRequest() async throws {
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, session: makeSession())
        do {
            _ = try await client.movieDetail(id: "../users")
            XCTFail("expected invalid input")
        } catch {
            XCTAssertEqual(error as? JavDBAPIError, .invalidInput)
        }
        do {
            _ = try await client.search("x", zone: "unknown")
            XCTFail("expected invalid input")
        } catch {
            XCTAssertEqual(error as? JavDBAPIError, .invalidInput)
        }
    }

    func testRejectsBearerTokenWithHeaderInjectionCharacters() {
        XCTAssertThrowsError(try JavDBClient(token: "fixture-token\r\nInjected: yes")) { error in
            XCTAssertEqual(error as? JavDBAPIError, .invalidInput)
        }
    }

    func testTokenVaultRejectsInvalidCharactersBeforeKeychainAccess() {
        XCTAssertThrowsError(try JavDBTokenVault.save("fixture-token\nInjected: yes")) { error in
            XCTAssertEqual(error as? JavDBTokenVaultError, .invalidToken)
        }
    }

    func testLoginRejectsBearerTokenWithInvalidCharacters() async throws {
        MockJavDBURLProtocol.install { _ in
            (#"{"success":true,"data":{"token":"bad\nvalue"}}"#, 200)
        }
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, session: makeSession())
        do {
            _ = try await client.login(username: "fixture-user", password: "fixture-password")
            XCTFail("expected invalid token to be rejected")
        } catch {
            XCTAssertEqual(error as? JavDBAPIError, .missingToken)
        }
    }

    func testSearchDropsItemsWithoutSafeStableIDsAndBoundsRemoteFields() async throws {
        let longTitle = String(repeating: "T", count: 700)
        let longActor = String(repeating: "A", count: 300)
        let payload: [String: Any] = [
            "success": true,
            "data": ["movies": [
                ["id": "https://bad.example/item", "number": "unsafe / code", "title": "Unsafe"],
                ["number": "SAFE-1", "title": longTitle, "actors": [longActor]],
                ["title": "No stable identifier"]
            ]]
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let fixture = try XCTUnwrap(String(data: data, encoding: .utf8))
        MockJavDBURLProtocol.install { _ in (fixture, 200) }
        let client = try JavDBClient(baseURL: URL(string: "https://javdb.test")!, session: makeSession())
        let page = try await client.search("fixture")
        XCTAssertEqual(page.movies.count, 1)
        XCTAssertEqual(page.movies[0].id, "SAFE-1")
        XCTAssertEqual(page.movies[0].title.unicodeScalars.count, 500)
        XCTAssertEqual(page.movies[0].cast.first?.unicodeScalars.count, 120)
    }

    private func formParameters(_ request: URLRequest) -> [String: String] {
        let body: Data
        if let directBody = request.httpBody {
            body = directBody
        } else if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while true {
                let count = buffer.withUnsafeMutableBufferPointer { bytes in
                    stream.read(bytes.baseAddress!, maxLength: bytes.count)
                }
                guard count > 0 else { break }
                data.append(buffer, count: count)
            }
            body = data
        } else {
            return [:]
        }
        guard let text = String(data: body, encoding: .utf8),
              let items = URLComponents(string: "?\(text)")?.queryItems else { return [:] }
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, new in new })
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockJavDBURLProtocol.self]
        return URLSession(configuration: configuration)
    }
}

private final class MockJavDBURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var currentHandler: ((URLRequest) -> (String, Int))?
    private static var currentFailure: Error?

    static func install(handler: @escaping (URLRequest) -> (String, Int)) {
        lock.lock()
        currentFailure = nil
        currentHandler = handler
        lock.unlock()
    }

    static func installFailure(_ error: Error) {
        lock.lock()
        currentHandler = nil
        currentFailure = error
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let handler = Self.currentHandler
        let failure = Self.currentFailure
        Self.lock.unlock()
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: JavDBAPIError.invalidResponse)
            return
        }
        if let failure {
            client?.urlProtocol(self, didFailWithError: failure)
            return
        }
        guard let handler else {
            client?.urlProtocol(self, didFailWithError: JavDBAPIError.invalidResponse)
            return
        }
        let result = handler(request)
        guard let response = HTTPURLResponse(url: url, statusCode: result.1,
                                             httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: JavDBAPIError.invalidResponse)
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(result.0.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
