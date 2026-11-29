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

    func testLiteralSearchAndPagination() throws {
        let store = try LocalCatalog(file: temporary())
        let rows = try [
            LocalRecord(source: "fixture", externalID: "A", title: "Museum 01"),
            LocalRecord(source: "fixture", externalID: "B", title: "Museum 02"),
            LocalRecord(source: "fixture", externalID: "C", title: "图书馆 100%"),
            LocalRecord(source: "fixture", externalID: "D_1", title: "Library")
        ]
        XCTAssertEqual(try store.addBatch(rows), 4)
        XCTAssertEqual(try store.records(query: "museum", limit: 1), [rows[0]])
        XCTAssertEqual(try store.records(query: "Museum", limit: 1, offset: 1), [rows[1]])
        XCTAssertEqual(try store.records(query: "%"), [rows[2]])
        XCTAssertEqual(try store.records(query: "_"), [rows[3]])
        XCTAssertEqual(try store.records(query: "图书馆"), [rows[2]])
        XCTAssertEqual(try store.records(query: "' OR 1=1 --"), [])
        XCTAssertThrowsError(try store.records(offset: -1))
        XCTAssertThrowsError(try store.records(query: String(repeating: "x", count: 201)))
        XCTAssertThrowsError(try store.addBatch([rows[0], rows[0]]))
        XCTAssertEqual(try store.count(), 4)
        XCTAssertEqual(try store.addBatch([rows[0]]), 0)
    }

    func testCompactImportPreviewAndExplicitSave() throws {
        let store = try LocalCatalog(file: temporary())
        let bytes = Data(#"{"schema_version":1,"records":[{"source":"fixture","external_id":"A","title":"博物馆"}]}"#.utf8)
        let preview = try CompactImport.parse(bytes)
        XCTAssertEqual(try store.count(), 0)
        XCTAssertEqual(preview.first?.title, "博物馆")
        XCTAssertEqual(try store.addBatch(preview), 1)
        XCTAssertEqual(try store.addBatch(preview), 0)
        XCTAssertEqual(try store.records(), preview)
        for raw in [
            #"{"schema_version":true,"records":[]}"#,
            #"{"schema_version":2,"records":[{"source":"fixture","external_id":"A","title":"Museum"}]}"#,
            #"{"schema_version":1,"records":[]}"#,
            #"{"schema_version":1,"records":[{"source":"fixture","external_id":"A","title":"Museum","note":"private"}]}"#,
            #"{"schema_version":1,"records":[{"source":"fixture","external_id":"A","title":"Museum"},{"source":"fixture","external_id":"A","title":"Other"}]}"#
        ] {
            XCTAssertThrowsError(try CompactImport.parse(Data(raw.utf8)))
        }
        XCTAssertThrowsError(try CompactImport.parse(Data(repeating: 0, count: CompactImport.maxBytes + 1)))
        XCTAssertEqual(try store.count(), 1)
    }

    func testVersionOneMigrationAndPersonalPersistence() throws {
        let path = try temporary()
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path.path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE local_records(source TEXT NOT NULL,external_id TEXT NOT NULL,title TEXT NOT NULL,PRIMARY KEY(source,external_id)); INSERT INTO local_records VALUES ('fixture','A','Museum'); PRAGMA application_id=1245922126; PRAGMA user_version=1;", nil,nil,nil), SQLITE_OK)
        sqlite3_close(db)
        let record = try LocalRecord(source:"fixture",externalID:"A",title:"Museum")
        var list: LocalList?
        do {
            let store = try LocalCatalog(file:path)
            XCTAssertEqual(try store.records(),[record])
            XCTAssertEqual(try store.state(for:record).status,.planned)
            XCTAssertFalse(try store.state(for:record).favorite)
            try store.setFavorite(record,enabled:true)
            try store.setStatus(record,status:.completed)
            try store.setNote(record,note:"私人笔记",expected:"")
            XCTAssertThrowsError(try store.setNote(record,note:"stale",expected:"")) {
                XCTAssertEqual($0 as? CatalogError,.conflict)
            }
            let created = try store.createList(name:"Museum list")
            list = created
            try store.addToList(record,list:created)
            try store.addToList(record,list:created)
            XCTAssertEqual(try store.members(of:created),[record])
            XCTAssertFalse(try store.add(record))
            XCTAssertEqual(try store.state(for:record).note,"私人笔记")
        }
        let reopened = try LocalCatalog(file:path)
        let saved = try XCTUnwrap(list)
        XCTAssertEqual(try reopened.favorites(),[record])
        XCTAssertEqual(try reopened.state(for:record).status,.completed)
        XCTAssertEqual(try reopened.state(for:record).note,"私人笔记")
        XCTAssertEqual(try reopened.lists(),[saved])
        XCTAssertEqual(try reopened.members(of:saved),[record])
        try reopened.removeFromList(record,list:saved)
        XCTAssertEqual(try reopened.members(of:saved),[])
        XCTAssertEqual(try reopened.records(),[record])
        let unknown = try LocalRecord(source:"fixture",externalID:"B",title:"Other")
        XCTAssertThrowsError(try reopened.addToList(unknown,list:saved))
        XCTAssertThrowsError(try reopened.setFavorite(unknown,enabled:true))
        XCTAssertThrowsError(try reopened.createList(name:" "))
        XCTAssertThrowsError(try reopened.setNote(record,note:String(repeating:"x",count:4001),expected:"私人笔记"))
    }

    func testRenameAndDeleteListPreservesRecords() throws {
        let catalog = try LocalCatalog(file: temporary())
        let record = try LocalRecord(source: "fixture", externalID: "M-1", title: "Museum")
        try catalog.add(record)
        let list = try catalog.createList(name: "Before")
        try catalog.addToList(record, list: list)
        try catalog.renameList(list, name: "After")
        XCTAssertThrowsError(try catalog.deleteList(list))
        let current = try XCTUnwrap(catalog.lists().first)
        XCTAssertEqual(current.name, "After")
        XCTAssertEqual(try catalog.members(of: current), [record])
        try catalog.deleteList(current)
        XCTAssertEqual(try catalog.lists(), [])
        XCTAssertEqual(try catalog.records(), [record])
        XCTAssertEqual(try catalog.members(of: current), [])
    }
}
