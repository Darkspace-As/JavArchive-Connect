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

    private func sqliteInteger(_ sql: String, path: URL) throws -> Int {
        var db: OpaquePointer?
        guard sqlite3_open_v2(path.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            sqlite3_close(db)
            throw CatalogError.storageUnavailable
        }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        let prepareResult = sql.withCString { sqlite3_prepare_v2(db, $0, -1, &statement, nil) }
        guard prepareResult == SQLITE_OK, let statement else {
            sqlite3_finalize(statement)
            throw CatalogError.storageUnavailable
        }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { throw CatalogError.storageUnavailable }
        return Int(sqlite3_column_int64(statement, 0))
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

    func testVersionTwoMigrationPreservesRecordsListsAndIndex() throws {
        let path = try temporary()
        let versionTwoSchema = """
        CREATE TABLE local_records(source TEXT NOT NULL,external_id TEXT NOT NULL,title TEXT NOT NULL,favorite INTEGER NOT NULL DEFAULT 0 CHECK(favorite IN (0,1)),status TEXT NOT NULL DEFAULT 'planned' CHECK(status IN ('planned','in_progress','completed','archived')),note TEXT NOT NULL DEFAULT '',PRIMARY KEY(source,external_id));
        CREATE TABLE local_lists(id TEXT PRIMARY KEY,name TEXT NOT NULL);
        CREATE TABLE local_list_items(list_id TEXT NOT NULL REFERENCES local_lists(id) ON DELETE CASCADE,source TEXT NOT NULL,external_id TEXT NOT NULL,PRIMARY KEY(list_id,source,external_id),FOREIGN KEY(source,external_id) REFERENCES local_records(source,external_id) ON DELETE CASCADE);
        INSERT INTO local_records(source,external_id,title,favorite,status,note) VALUES ('fixture','A','Museum',1,'completed','existing note');
        INSERT INTO local_lists(id,name) VALUES ('list-1','Legacy list');
        INSERT INTO local_list_items(list_id,source,external_id) VALUES ('list-1','fixture','A');
        PRAGMA application_id=1245922126;
        PRAGMA user_version=2;
        """
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path.path, &db), SQLITE_OK)
        let fixtureResult = versionTwoSchema.withCString { sqlite3_exec(db, $0, nil, nil, nil) }
        XCTAssertEqual(fixtureResult, SQLITE_OK)
        sqlite3_close(db)

        let record = try LocalRecord(source:"fixture",externalID:"A",title:"Museum")
        let list = LocalList(id:"list-1",name:"Legacy list")
        do {
            let catalog = try LocalCatalog(file:path)
            XCTAssertEqual(try catalog.records(),[record])
            let state = try catalog.state(for:record)
            XCTAssertTrue(state.favorite)
            XCTAssertEqual(state.status,.completed)
            XCTAssertEqual(state.note,"existing note")
            let info = try catalog.referenceInfo(for:record)
            XCTAssertEqual(info.category,.other)
            XCTAssertEqual(info.summary,"")
            XCTAssertEqual(try catalog.lists(),[list])
            XCTAssertEqual(try catalog.members(of:list),[record])
        }
        XCTAssertEqual(try sqliteInteger("PRAGMA user_version",path:path),3)
        XCTAssertEqual(try sqliteInteger("SELECT count(*) FROM sqlite_master WHERE type='index' AND name='local_records_category_title'",path:path),1)
    }

    func testFailedVersionTwoMigrationRollsBackSchemaChanges() throws {
        let path = try temporary()
        let incompleteVersionTwoSchema = """
        CREATE TABLE local_records(source TEXT NOT NULL,external_id TEXT NOT NULL,title TEXT NOT NULL,favorite INTEGER NOT NULL DEFAULT 0 CHECK(favorite IN (0,1)),status TEXT NOT NULL DEFAULT 'planned' CHECK(status IN ('planned','in_progress','completed','archived')),note TEXT NOT NULL DEFAULT '',PRIMARY KEY(source,external_id));
        PRAGMA application_id=1245922126;
        PRAGMA user_version=2;
        """
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path.path, &db), SQLITE_OK)
        let fixtureResult = incompleteVersionTwoSchema.withCString { sqlite3_exec(db, $0, nil, nil, nil) }
        XCTAssertEqual(fixtureResult, SQLITE_OK)
        sqlite3_close(db)

        XCTAssertThrowsError(try LocalCatalog(file:path))
        XCTAssertEqual(try sqliteInteger("PRAGMA user_version",path:path),2)
        XCTAssertEqual(try sqliteInteger("SELECT count(*) FROM sqlite_master WHERE type='index' AND name='local_records_category_title'",path:path),0)
        XCTAssertEqual(try sqliteInteger("SELECT count(*) FROM pragma_table_info('local_records') WHERE name='category'",path:path),0)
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

    func testReferenceMigrationFiltersAndBackup() throws {
        let store = try LocalCatalog(file:temporary())
        let museum = try LocalRecord(source:"fixture",externalID:"M1",title:"Museum")
        let science = try LocalRecord(source:"fixture",externalID:"S1",title:"Science")
        let info = try ReferenceInfo(category:.history,summary:"Ordinary museum reference")
        XCTAssertTrue(try store.addReference(museum,info:info))
        XCTAssertFalse(try store.addReference(museum,info:ReferenceInfo(category:.art)))
        XCTAssertTrue(try store.addReference(science,info:ReferenceInfo(category:.science)))
        XCTAssertEqual(try store.referenceInfo(for:museum),info)
        XCTAssertThrowsError(try store.setReferenceInfo(museum,info:ReferenceInfo(category:.art),expected:ReferenceInfo()))
        try store.setFavorite(museum,enabled:true)
        try store.setStatus(museum,status:.completed)
        try store.setNote(museum,note:"Private example",expected:"")
        let list = try store.createList(name:"Museum references")
        try store.addToList(museum,list:list)
        XCTAssertEqual(try store.records(category:.history),[museum])
        XCTAssertEqual(try store.records(query:"M1",favoriteOnly:true,status:.completed),[museum])
        XCTAssertEqual(try store.records(category:.science,favoriteOnly:true),[])
        XCTAssertEqual(try store.records(order:.identity),[museum,science])
        let snapshot = try PrivateLibraryBackup.parse(store.privateBackup().encoded())
        XCTAssertEqual(snapshot.recordCount,2)
        XCTAssertEqual(snapshot.listCount,1)
        XCTAssertThrowsError(try store.restorePrivateBackup(snapshot))
        XCTAssertEqual(try store.count(),2)
        let restored = try LocalCatalog(file:temporary())
        try restored.restorePrivateBackup(snapshot)
        XCTAssertEqual(try restored.referenceInfo(for:museum),info)
        XCTAssertEqual(try restored.state(for:museum),try store.state(for:museum))
        let newList = try XCTUnwrap(restored.lists().first)
        XCTAssertEqual(newList.name,list.name)
        XCTAssertEqual(try restored.members(of:newList),[museum])
        XCTAssertThrowsError(try PrivateLibraryBackup.parse(Data(#"{"version":2,"records":[],"lists":[]}"#.utf8)))
        XCTAssertThrowsError(try PrivateLibraryBackup.parse(Data(#"{"version":1,"records":[],"lists":[{"name":"Foreign","members":[{"source":"fixture","externalID":"X"}]}]}"#.utf8)))
    }

    func testPrivateBackupPreservesPersonalDataAndKeepsCredentialsSeparateFromKnowledgeExport() throws {
        let store = try LocalCatalog(file: temporary())
        let record = try LocalRecord(source: "fixture", externalID: "M-1", title: "Museum")
        let privateNote = "private-note-canary"
        let privateListName = "private-list-canary"
        try store.add(record)
        try store.setFavorite(record, enabled: true)
        try store.setNote(record, note: privateNote, expected: "")
        let list = try store.createList(name: privateListName)
        try store.addToList(record, list: list)

        let ordinaryData = try LocalExport.render([record], format: .json)
        let ordinaryObject = try XCTUnwrap(JSONSerialization.jsonObject(with: ordinaryData) as? [String: Any])
        let ordinaryRows = try XCTUnwrap(ordinaryObject["records"] as? [[String: Any]])
        let ordinaryRow = try XCTUnwrap(ordinaryRows.first)
        XCTAssertEqual(Set(ordinaryRow.keys), Set(["source", "external_id", "title"]))
        let ordinaryText = String(decoding: ordinaryData, as: UTF8.self)
        XCTAssertFalse(ordinaryText.contains(privateNote))
        XCTAssertFalse(ordinaryText.contains(privateListName))

        let backupData = try store.privateBackup().encoded()
        let backupObject = try XCTUnwrap(JSONSerialization.jsonObject(with: backupData) as? [String: Any])
        let backupRows = try XCTUnwrap(backupObject["records"] as? [[String: Any]])
        let backupLists = try XCTUnwrap(backupObject["lists"] as? [[String: Any]])
        XCTAssertEqual(backupRows.first?["note"] as? String, privateNote)
        XCTAssertEqual(backupRows.first?["favorite"] as? Bool, true)
        XCTAssertEqual(backupLists.first?["name"] as? String, privateListName)
        let serializedKeys = Set(backupObject.keys)
            .union(backupRows.flatMap { $0.keys })
            .union(backupLists.flatMap { $0.keys })
        XCTAssertTrue(serializedKeys.isDisjoint(with: ["token", "password", "credential", "authorization"]))

        let restored = try LocalCatalog(file: temporary())
        try restored.restorePrivateBackup(try PrivateLibraryBackup.parse(backupData))
        XCTAssertEqual(try restored.state(for: record).note, privateNote)
        XCTAssertTrue(try restored.state(for: record).favorite)
        let restoredList = try XCTUnwrap(restored.lists().first)
        XCTAssertEqual(restoredList.name, privateListName)
        XCTAssertEqual(try restored.members(of: restoredList), [record])
    }
}
