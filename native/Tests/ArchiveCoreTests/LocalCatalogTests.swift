import Foundation
import XCTest
import CSQLite
@testable import ArchiveCore

final class LocalCatalogTests: XCTestCase {
    private func temporary() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: dir) }
        return dir.appendingPathComponent("native.sqlite")
    }

    func testPersistenceAndNoOverwrite() throws {
        let path = try temporary()
        let record = try LocalRecord(source: "fixture", externalID: "M-1", title: "博物馆")
        do {
            let store = try LocalCatalog(file: path)
            XCTAssertEqual(try store.count(), 0)
            XCTAssertTrue(try store.add(record))
            XCTAssertFalse(try store.add(LocalRecord(source: "fixture", externalID: "M-1", title: "Other")))
            XCTAssertEqual(try store.count(), 1)
        }
        let reopened = try LocalCatalog(file: path)
        XCTAssertEqual(try reopened.records(), [record])
        XCTAssertThrowsError(try reopened.records(limit: 101))
    }

    func testRecordValidation() {
        XCTAssertThrowsError(try LocalRecord(source: "", externalID: "A", title: "Test"))
        XCTAssertThrowsError(try LocalRecord(source: "fixture", externalID: "A", title: "x\0y"))
        XCTAssertThrowsError(try LocalRecord(source: "fixture", externalID: "A", title: String(repeating: "x", count: 501)))
    }

    func testRejectForeignDatabase() throws {
        let path = try temporary()
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path.path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE foreign_data(id TEXT)", nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
        XCTAssertThrowsError(try LocalCatalog(file: path)) {
            XCTAssertEqual($0 as? CatalogError, .unsupportedSchema)
        }
    }
}
