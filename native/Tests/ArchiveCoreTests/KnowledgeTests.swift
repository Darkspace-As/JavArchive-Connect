import Foundation
import CoreGraphics
import XCTest
@testable import ArchiveCore

final class KnowledgeTests: XCTestCase {
    func testExportRoundTripAndEscaping() throws {
        let rows = try [
            LocalRecord(source:"fixture",externalID:"A",title:"=SUM(1,2)"),
            LocalRecord(source:"fixture",externalID:"B",title:"[[Museum]] <script>")
        ]
        XCTAssertEqual(try CompactImport.parse(LocalExport.render(rows,format:.json)),rows)
        let md = String(decoding:try LocalExport.render(rows,format:.md),as:UTF8.self)
        XCTAssertFalse(md.contains("[[Museum]]"))
        XCTAssertFalse(md.contains("<script>"))
        XCTAssertTrue(md.contains("&#91;"))
        let csv = String(decoding:try LocalExport.render(rows,format:.csv),as:UTF8.self)
        XCTAssertTrue(csv.contains("\"'=SUM(1,2)\""))
        XCTAssertThrowsError(try LocalExport.render([],format:.md))
        XCTAssertThrowsError(try LocalExport.render([rows[0],rows[0]],format:.json))
    }

    func testTokenValidationAndDraft() throws {
        XCTAssertTrue(NotionConnection.validToken("fixture-token"))
        XCTAssertFalse(NotionConnection.validToken("fixture\ninjected"))
        XCTAssertFalse(NotionConnection.validToken(""))
        let page = AuthorizedPage(id:UUID(),title:"Museum")
        let rows = try [LocalRecord(source:"fixture",externalID:"A",title:"Museum"),
                        LocalRecord(source:"fixture",externalID:"B",title:"Library")]
        let first = try NotionConnection.Draft(parent:page,records:rows)
        let second = try NotionConnection.Draft(parent:page,records:Array(rows.reversed()))
        XCTAssertEqual(first.digest,second.digest)
        XCTAssertEqual(first.digest.count,64)
        XCTAssertNotEqual(first.digest,try NotionConnection.Draft(parent:AuthorizedPage(id:UUID(),title:"Museum"),records:rows).digest)
    }

    func testMockedAuthorizedSearchAndCreate() async throws {
        let parent = UUID()
        let created = UUID()
        let client = try NotionConnection(token:"fixture-token",transport:{ request in
            XCTAssertEqual(request.url?.host,"api.notion.com")
            XCTAssertEqual(request.value(forHTTPHeaderField:"Authorization"),"Bearer fixture-token")
            XCTAssertEqual(request.value(forHTTPHeaderField:"Notion-Version"),"2026-03-11")
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with:XCTUnwrap(request.httpBody)) as? [String:Any])
            let payload: [String:Any]
            if request.url?.path == "/v1/search" {
                XCTAssertEqual(body["query"] as? String,"Museum")
                payload = ["has_more":false,"results":[["object":"page","id":parent.uuidString,
                    "properties":["title":["type":"title","title":[["plain_text":"Museum"]]]]],
                    ["object":"page","id":UUID().uuidString,"in_trash":true]]]
            } else {
                XCTAssertEqual(request.url?.path,"/v1/pages")
                let target = try XCTUnwrap(body["parent"] as? [String:Any])
                XCTAssertEqual(target["page_id"] as? String,parent.uuidString)
                XCTAssertEqual((body["children"] as? [[String:Any]])?.count,1)
                payload = ["object":"page","id":created.uuidString]
            }
            let response = try XCTUnwrap(HTTPURLResponse(url:XCTUnwrap(request.url),statusCode:200,httpVersion:nil,headerFields:nil))
            return (try JSONSerialization.data(withJSONObject:payload),response)
        })
        let found = try await client.search(query:"Museum")
        XCTAssertEqual(found.pages,[AuthorizedPage(id:parent,title:"Museum")])
        XCTAssertNil(found.nextCursor)
        let draft = try NotionConnection.Draft(parent:XCTUnwrap(found.pages.first),records:[LocalRecord(source:"fixture",externalID:"A",title:"Museum")])
        let result = try await client.send(draft)
        XCTAssertEqual(result,created)
    }

    func testRejectNonSuccessResponse() async throws {
        let client = try NotionConnection(token:"fixture-token",transport:{ request in
            let response = try XCTUnwrap(HTTPURLResponse(url:XCTUnwrap(request.url),statusCode:403,httpVersion:nil,headerFields:nil))
            return (Data("{}".utf8),response)
        })
        do {
            _ = try await client.search(query:"Museum")
            XCTFail("Expected rejection")
        } catch ConnectionError.invalidResponse {}
    }

    func testTransportOfflineAndTimeoutMapToUnavailable() async throws {
        for transportError in [URLError(.notConnectedToInternet), URLError(.timedOut)] {
            let client = try NotionConnection(token:"fixture-token",transport:{ _ in throw transportError })
            do {
                _ = try await client.search(query:"Museum")
                XCTFail("expected unavailable transport")
            } catch ConnectionError.unavailable {
                // Transport details are normalized rather than exposed to callers.
            } catch {
                XCTFail("unexpected transport error: \(error)")
            }
        }
    }

    func testTransportCancellationRemainsCancellation() async throws {
        let client = try NotionConnection(token:"fixture-token",transport:{ _ in throw CancellationError() })
        do {
            _ = try await client.search(query:"Museum")
            XCTFail("expected cancellation")
        } catch is CancellationError {
            // Cancellation must remain distinct from an unavailable service.
        }
    }

    func testPDFContainsReadablePages() throws {
        let records = try [
            LocalRecord(source: "fixture", externalID: "A", title: "Museum"),
            LocalRecord(source: "fixture", externalID: "B", title: "图书馆")
        ]
        let bytes = try LocalExport.render(records, format: .pdf)
        XCTAssertTrue(bytes.starts(with: Data("%PDF-".utf8)))
        let provider = try XCTUnwrap(CGDataProvider(data: bytes as CFData))
        let pdf = try XCTUnwrap(CGPDFDocument(provider))
        XCTAssertEqual(pdf.numberOfPages, 2)
        XCTAssertNotNil(pdf.page(at: 1))
    }

    func testPortablePythonCompactFixture() throws {
        let input = Data(#"{"schema_version":1,"records":[{"title":"博物馆","source":"fixture","external_id":"M-1"}]}"#.utf8)
        let records = try CompactImport.parse(input)
        XCTAssertEqual(records.first?.title, "博物馆")
        XCTAssertEqual(try CompactImport.parse(LocalExport.render(records, format: .json)), records)
    }
}
