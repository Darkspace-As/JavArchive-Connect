import Foundation
import XCTest
@testable import ArchiveCore

final class FilmRegistryTests: XCTestCase {
    private static let sample = Data(#"{"results":[{"id":"http://www.loc.gov/item/001234/","title":"Historical film fixture","date":"1910","description":["Ordinary archive fixture"],"contributor":["Archive contributor"],"image_url":["https://tile.loc.gov/storage-services/service/example.jpg"],"access_restricted":false},{"id":"https://www.loc.gov/item/001234/","title":"Duplicate"},{"id":"https://elsewhere.invalid/item/2/","title":"Foreign record"},{"id":"https://www.loc.gov/item/3/","title":"Restricted","access_restricted":true}],"pagination":{"total":22}}"#.utf8)

    func testProjectionAndURLValidation() throws {
        let result = try FilmRegistry.decode(Self.sample,number:1)
        XCTAssertEqual(result.films.count,1)
        let film = try XCTUnwrap(result.films.first)
        XCTAssertEqual(film.id,"001234")
        XCTAssertEqual(film.title,"Historical film fixture")
        XCTAssertEqual(film.sourceURL.absoluteString,"https://www.loc.gov/item/001234/")
        XCTAssertEqual(film.thumbnail?.host,"tile.loc.gov")
        XCTAssertTrue(result.hasMore)
        XCTAssertNil(FilmRegistry.safeImage("http://tile.loc.gov/service/sample.jpg"))
        XCTAssertNil(FilmRegistry.safeImage("https://tile.loc.gov.evil.invalid/service/sample.jpg"))
        XCTAssertNil(FilmRegistry.safeImage("https://user@tile.loc.gov/service/sample.jpg"))
        XCTAssertNil(FilmRegistry.safeImage("https://tile.loc.gov/other/sample.jpg"))
    }

    func testEncodedQueryAndCache() async throws {
        let registry = FilmRegistry(transport:{ request in
            let components = try XCTUnwrap(URLComponents(url:XCTUnwrap(request.url),resolvingAgainstBaseURL:false))
            XCTAssertEqual(components.host,"www.loc.gov")
            XCTAssertEqual(components.path,"/collections/selections-from-the-national-film-registry/")
            XCTAssertEqual(components.queryItems?.first(where:{$0.name=="q"})?.value,"film & history")
            XCTAssertEqual(components.queryItems?.first(where:{$0.name=="sp"})?.value,"1")
            XCTAssertNil(request.value(forHTTPHeaderField:"Authorization"))
            let response = try XCTUnwrap(HTTPURLResponse(url:XCTUnwrap(request.url),statusCode:200,httpVersion:nil,headerFields:["Content-Type":"application/json"]))
            return (Self.sample,response)
        },minimumInterval:0)
        let result = try await registry.page(query:"film & history")
        let cached = await registry.cached(query:"film & history",number:1)
        XCTAssertEqual(result.films,cached?.films)
        do { _ = try await registry.page(number:31); XCTFail("Expected invalid query") }
        catch FilmServiceError.invalidQuery {}
    }

    func testRateLimitAndUnexpectedResponse() async throws {
        let registry = FilmRegistry(transport:{ request in
            let response = try XCTUnwrap(HTTPURLResponse(url:XCTUnwrap(request.url),statusCode:429,httpVersion:nil,headerFields:nil))
            return (Data(),response)
        },minimumInterval:0)
        for _ in 0..<2 {
            do { _ = try await registry.page(refresh:true); XCTFail("Expected blocked request") }
            catch FilmServiceError.rateLimited {}
        }
        XCTAssertThrowsError(try FilmRegistry.decode(Data("<html>".utf8),number:1))
    }

    func testLiveCollection() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JAVCONNECT_LIVE_SMOKE"] == "1",
                          "Live source check runs only in dedicated workflow")
        let result = try await FilmRegistry().page()
        XCTAssertFalse(result.films.isEmpty,"Official archive must return valid records")
        XCTAssertTrue(result.films.allSatisfy { $0.sourceURL.host == "www.loc.gov" })
    }
}
