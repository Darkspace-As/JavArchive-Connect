import Foundation
import CSQLite

public enum CatalogError: Error, Equatable {
    case invalidRecord, invalidLimit, unsupportedSchema, storageUnavailable, invalidImport, conflict, notFound
}

public struct LocalRecord: Equatable, Identifiable {
    public struct Identity: Hashable {
        public let source: String
        public let externalID: String
    }
    public let source: String
    public let externalID: String
    public let title: String
    public var id: Identity { Identity(source: source, externalID: externalID) }

    public init(source: String, externalID: String, title: String) throws {
        for (value, limit) in [(source, 80), (externalID, 200), (title, 500)] {
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  value.unicodeScalars.count <= limit, !value.contains("\0") else {
                throw CatalogError.invalidRecord
            }
        }
        self.source = source
        self.externalID = externalID
        self.title = title
    }
}

/// Separate, local-only SQLite schema. Confine each instance to one execution context.
/// This is not the Python database format and must never be pointed at that database.
public final class LocalCatalog {
    private var db: OpaquePointer?
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    public init(file: URL) throws {
        guard file.isFileURL else { throw CatalogError.storageUnavailable }
        let rc = sqlite3_open_v2(file.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil)
        guard rc == SQLITE_OK else {
            sqlite3_close(db)
            db = nil
            throw CatalogError.storageUnavailable
        }
        do {
            guard sqlite3_busy_timeout(db, 5000) == SQLITE_OK else { throw CatalogError.storageUnavailable }
            try execute("PRAGMA foreign_keys=ON")
            try execute("BEGIN IMMEDIATE")
            do {
                let version = try integer("PRAGMA user_version")
                if version == 0 {
                    // Refuse any existing application schema rather than reusing it.
                    guard try integer("PRAGMA application_id") == 0,
                          try integer("SELECT count(*) FROM sqlite_master WHERE name NOT LIKE 'sqlite_%'") == 0 else {
                        throw CatalogError.unsupportedSchema
                    }
                    try execute("CREATE TABLE local_records (source TEXT NOT NULL, external_id TEXT NOT NULL, title TEXT NOT NULL, PRIMARY KEY(source, external_id))")
                    try execute("PRAGMA application_id=1245922126")
                    try execute("PRAGMA user_version=1")
                } else {
                    guard (1...3).contains(version), try integer("PRAGMA application_id") == 1245922126 else {
                        throw CatalogError.unsupportedSchema
                    }
                    // Verify the expected projection can be prepared before exposing the store.
                    _ = try integer("SELECT count(*) FROM local_records")
                }
                if version < 2 {
                    try execute("ALTER TABLE local_records ADD COLUMN favorite INTEGER NOT NULL DEFAULT 0 CHECK(favorite IN (0,1))")
                    try execute("ALTER TABLE local_records ADD COLUMN status TEXT NOT NULL DEFAULT 'planned' CHECK(status IN ('planned','in_progress','completed','archived'))")
                    try execute("ALTER TABLE local_records ADD COLUMN note TEXT NOT NULL DEFAULT ''")
                    try execute("CREATE TABLE local_lists(id TEXT PRIMARY KEY, name TEXT NOT NULL)")
                    try execute("CREATE TABLE local_list_items(list_id TEXT NOT NULL REFERENCES local_lists(id) ON DELETE CASCADE, source TEXT NOT NULL, external_id TEXT NOT NULL, PRIMARY KEY(list_id,source,external_id), FOREIGN KEY(source,external_id) REFERENCES local_records(source,external_id) ON DELETE CASCADE)")
                    try execute("PRAGMA user_version=2")
                }
                if version < 3 {
                    try execute("ALTER TABLE local_records ADD COLUMN category TEXT NOT NULL DEFAULT 'other'")
                    try execute("ALTER TABLE local_records ADD COLUMN summary TEXT NOT NULL DEFAULT ''")
                    try execute("CREATE INDEX local_records_category_title ON local_records(category,title,source,external_id)")
                    try execute("PRAGMA user_version=3")
                }
                _ = try integer("SELECT count(category)+count(summary) FROM local_records")
                _ = try integer("SELECT count(favorite)+count(status)+count(note) FROM local_records")
                _ = try integer("SELECT count(*) FROM local_lists")
                _ = try integer("SELECT count(*) FROM local_list_items")
                try execute("COMMIT")
            } catch {
                try? execute("ROLLBACK")
                throw error
            }
        } catch {
            sqlite3_close(db)
            db = nil
            throw error
        }
    }

    deinit { sqlite3_close(db) }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw CatalogError.storageUnavailable
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            sqlite3_finalize(statement)
            throw CatalogError.storageUnavailable
        }
        return statement
    }

    private func integer(_ sql: String) throws -> Int {
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { throw CatalogError.storageUnavailable }
        return Int(sqlite3_column_int64(statement, 0))
    }

    public func count() throws -> Int {
        try integer("SELECT count(*) FROM local_records")
    }

    /// Explicit write. Duplicate identity is preserved without overwriting.
    @discardableResult
    public func add(_ record: LocalRecord) throws -> Bool {
        let statement = try prepare("INSERT INTO local_records(source, external_id, title) VALUES (?, ?, ?) ON CONFLICT(source, external_id) DO NOTHING")
        defer { sqlite3_finalize(statement) }
        for (index, value) in [record.source, record.externalID, record.title].enumerated() {
            let result = value.withCString {
                sqlite3_bind_text(statement, Int32(index + 1), $0, -1, Self.transient)
            }
            guard result == SQLITE_OK else { throw CatalogError.storageUnavailable }
        }
        guard sqlite3_step(statement) == SQLITE_DONE else { throw CatalogError.storageUnavailable }
        return sqlite3_changes(db) == 1
    }

    /// Explicit transaction: either all non-duplicate records are saved or none.
    public func addBatch(_ records: [LocalRecord]) throws -> Int {
        guard (1...100).contains(records.count),
              Set(records.map(\.id)).count == records.count else { throw CatalogError.invalidImport }
        try execute("BEGIN IMMEDIATE")
        do {
            var inserted = 0
            for record in records {
                if try add(record) { inserted += 1 }
            }
            try execute("COMMIT")
            return inserted
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    public func records(query: String = "", limit: Int = 50, offset: Int = 0,
                        category: ReferenceCategory? = nil, favoriteOnly: Bool = false,
                        status: RecordStatus? = nil, order: ReferenceOrder = .title) throws -> [LocalRecord] {
        guard (1...100).contains(limit), (0...100000).contains(offset),
              query.unicodeScalars.count <= 200, !query.contains("\0") else { throw CatalogError.invalidLimit }
        let sort = order == .title ? "title, source, external_id" : "source, external_id, title"
        let statement = try prepare("SELECT source, external_id, title FROM local_records WHERE (? = '' OR instr(lower(title),lower(?)) > 0 OR instr(lower(external_id),lower(?)) > 0) AND (? = '' OR category = ?) AND (? = '0' OR favorite = 1) AND (? = '' OR status = ?) ORDER BY \(sort) LIMIT ? OFFSET ?")
        defer { sqlite3_finalize(statement) }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = category?.rawValue ?? ""
        let state = status?.rawValue ?? ""
        try bind([term,term,term,kind,kind,favoriteOnly ? "1":"0",state,state],to:statement)
        guard sqlite3_bind_int(statement,9,Int32(limit)) == SQLITE_OK,
              sqlite3_bind_int(statement,10,Int32(offset)) == SQLITE_OK else { throw CatalogError.storageUnavailable }
        var result: [LocalRecord] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_DONE: return result
            case SQLITE_ROW:
                var values: [String] = []
                for index in 0..<3 {
                    guard let pointer = sqlite3_column_text(statement, Int32(index)),
                          let value = String(validatingCString: UnsafeRawPointer(pointer).assumingMemoryBound(to: CChar.self)) else {
                        throw CatalogError.storageUnavailable
                    }
                    values.append(value)
                }
                result.append(try LocalRecord(source: values[0], externalID: values[1], title: values[2]))
            default: throw CatalogError.storageUnavailable
            }
        }
    }
}


public enum RecordStatus: String, CaseIterable, Identifiable, Codable {
    case planned, inProgress = "in_progress", completed, archived
    public var id: String { rawValue }
}
public struct RecordState: Equatable {
    public let favorite: Bool
    public let status: RecordStatus
    public let note: String
}
public struct LocalList: Identifiable, Equatable {
    public let id: String
    public let name: String
}

extension LocalCatalog {
    private func bind(_ values: [String], to statement: OpaquePointer) throws {
        for (index, value) in values.enumerated() {
            guard value.withCString({ sqlite3_bind_text(statement, Int32(index+1), $0, -1, Self.transient) }) == SQLITE_OK else { throw CatalogError.storageUnavailable }
        }
    }

    private func string(_ statement: OpaquePointer, _ index: Int32) throws -> String {
        guard let pointer = sqlite3_column_text(statement, index),
              let value = String(validatingCString: UnsafeRawPointer(pointer).assumingMemoryBound(to: CChar.self)) else {
            throw CatalogError.storageUnavailable
        }
        return value
    }

    private func update(_ sql: String, _ values: [String]) throws -> Int {
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        try bind(values, to: stmt)
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw CatalogError.storageUnavailable }
        return Int(sqlite3_changes(db))
    }

    public func state(for record: LocalRecord) throws -> RecordState {
        let stmt = try prepare("SELECT favorite,status,note FROM local_records WHERE source=? AND external_id=?")
        defer { sqlite3_finalize(stmt) }
        try bind([record.source,record.externalID], to: stmt)
        let result = sqlite3_step(stmt)
        if result == SQLITE_DONE { throw CatalogError.notFound }
        guard result == SQLITE_ROW, let status = RecordStatus(rawValue: try string(stmt, 1)) else { throw CatalogError.storageUnavailable }
        return RecordState(favorite: sqlite3_column_int(stmt,0) == 1, status: status, note: try string(stmt,2))
    }

    public func setFavorite(_ record: LocalRecord, enabled: Bool) throws {
        guard try update("UPDATE local_records SET favorite=? WHERE source=? AND external_id=?", [enabled ? "1":"0",record.source,record.externalID]) == 1 else { throw CatalogError.notFound }
    }

    public func setStatus(_ record: LocalRecord, status: RecordStatus) throws {
        guard try update("UPDATE local_records SET status=? WHERE source=? AND external_id=?", [status.rawValue,record.source,record.externalID]) == 1 else { throw CatalogError.notFound }
    }

    public func setNote(_ record: LocalRecord, note: String, expected: String) throws {
        guard note.unicodeScalars.count <= 4000, expected.unicodeScalars.count <= 4000,
              !note.contains("\0"), !expected.contains("\0") else { throw CatalogError.invalidRecord }
        guard try update("UPDATE local_records SET note=? WHERE source=? AND external_id=? AND note=?", [note,record.source,record.externalID,expected]) == 1 else { throw CatalogError.conflict }
    }

    public func createList(name: String) throws -> LocalList {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.unicodeScalars.count <= 100, !trimmed.contains("\0") else { throw CatalogError.invalidRecord }
        let list = LocalList(id: UUID().uuidString, name: trimmed)
        _ = try update("INSERT INTO local_lists(id,name) VALUES (?,?)", [list.id,list.name])
        return list
    }

    public func renameList(_ list: LocalList, name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.unicodeScalars.count <= 100, !trimmed.contains("\0") else { throw CatalogError.invalidRecord }
        guard try update("UPDATE local_lists SET name=? WHERE id=? AND name=?", [trimmed,list.id,list.name]) == 1 else { throw CatalogError.conflict }
    }

    /// Only list membership is removed via the foreign key cascade; records are preserved.
    public func deleteList(_ list: LocalList) throws {
        guard try update("DELETE FROM local_lists WHERE id=? AND name=?", [list.id,list.name]) == 1 else { throw CatalogError.conflict }
    }

    public func lists(limit: Int = 100, offset: Int = 0) throws -> [LocalList] {
        guard (1...100).contains(limit), (0...100000).contains(offset) else { throw CatalogError.invalidLimit }
        let stmt = try prepare("SELECT id,name FROM local_lists ORDER BY name,id LIMIT ? OFFSET ?")
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_bind_int(stmt,1,Int32(limit)) == SQLITE_OK, sqlite3_bind_int(stmt,2,Int32(offset)) == SQLITE_OK else { throw CatalogError.storageUnavailable }
        var result: [LocalList] = []
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_DONE: return result
            case SQLITE_ROW: result.append(LocalList(id:try string(stmt,0),name:try string(stmt,1)))
            default: throw CatalogError.storageUnavailable
            }
        }
    }

    public func addToList(_ record: LocalRecord, list: LocalList) throws {
        _ = try update("INSERT INTO local_list_items(list_id,source,external_id) VALUES (?,?,?) ON CONFLICT DO NOTHING", [list.id,record.source,record.externalID])
    }

    public func removeFromList(_ record: LocalRecord, list: LocalList) throws {
        _ = try update("DELETE FROM local_list_items WHERE list_id=? AND source=? AND external_id=?", [list.id,record.source,record.externalID])
    }

    public func members(of list: LocalList, limit: Int = 100, offset: Int = 0) throws -> [LocalRecord] {
        try filteredRecords(listID:list.id, favoriteOnly:false, limit:limit, offset:offset)
    }

    public func favorites(limit: Int = 100, offset: Int = 0) throws -> [LocalRecord] {
        try filteredRecords(listID:nil, favoriteOnly:true, limit:limit, offset:offset)
    }

    private func filteredRecords(listID: String?, favoriteOnly: Bool, limit: Int, offset: Int) throws -> [LocalRecord] {
        guard (1...100).contains(limit), (0...100000).contains(offset) else { throw CatalogError.invalidLimit }
        let sql = favoriteOnly
            ? "SELECT source,external_id,title FROM local_records WHERE favorite=1 ORDER BY title,source,external_id LIMIT ? OFFSET ?"
            : "SELECT r.source,r.external_id,r.title FROM local_records r JOIN local_list_items i ON r.source=i.source AND r.external_id=i.external_id WHERE i.list_id=? ORDER BY r.title,r.source,r.external_id LIMIT ? OFFSET ?"
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        var index: Int32 = 1
        if let listID { try bind([listID],to:stmt); index = 2 }
        guard sqlite3_bind_int(stmt,index,Int32(limit)) == SQLITE_OK, sqlite3_bind_int(stmt,index+1,Int32(offset)) == SQLITE_OK else { throw CatalogError.storageUnavailable }
        var result: [LocalRecord] = []
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_DONE: return result
            case SQLITE_ROW: result.append(try LocalRecord(source:string(stmt,0),externalID:string(stmt,1),title:string(stmt,2)))
            default: throw CatalogError.storageUnavailable
            }
        }
    }
}


public enum ReferenceCategory: String, CaseIterable, Identifiable, Codable {
    case architecture, art, history, science, literature, other
    public var id: String { rawValue }
}
public enum ReferenceOrder: String, CaseIterable, Identifiable {
    case title, identity
    public var id: String { rawValue }
}
public struct ReferenceInfo: Equatable {
    public let category: ReferenceCategory
    public let summary: String
    public init(category: ReferenceCategory = .other, summary: String = "") throws {
        guard summary.unicodeScalars.count <= 2000, !summary.contains("\0") else { throw CatalogError.invalidRecord }
        self.category = category
        self.summary = summary
    }
}
extension LocalCatalog {
    /// Insert and classify in one transaction; never modify an existing identity.
    public func addReference(_ record: LocalRecord, info: ReferenceInfo) throws -> Bool {
        try execute("BEGIN IMMEDIATE")
        do {
            let inserted = try add(record)
            if inserted { try setReferenceInfo(record,info:info,expected:ReferenceInfo()) }
            try execute("COMMIT")
            return inserted
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }
    public func referenceInfo(for record: LocalRecord) throws -> ReferenceInfo {
        let stmt = try prepare("SELECT category,summary FROM local_records WHERE source=? AND external_id=?")
        defer { sqlite3_finalize(stmt) }
        try bind([record.source,record.externalID],to:stmt)
        guard sqlite3_step(stmt) == SQLITE_ROW,
              let category = ReferenceCategory(rawValue:try string(stmt,0)) else { throw CatalogError.notFound }
        return try ReferenceInfo(category:category,summary:string(stmt,1))
    }
    public func setReferenceInfo(_ record: LocalRecord, info: ReferenceInfo, expected: ReferenceInfo) throws {
        guard try update("UPDATE local_records SET category=?,summary=? WHERE source=? AND external_id=? AND category=? AND summary=?",
                         [info.category.rawValue,info.summary,record.source,record.externalID,expected.category.rawValue,expected.summary]) == 1 else {
            throw CatalogError.conflict
        }
    }
}


/// A bounded plaintext backup of this app's own local ordinary reference library.
/// Credentials and external connection receipts are never included.
public struct PrivateLibraryBackup: Codable {
    public static let maxBytes = 8 * 1024 * 1024
    private let version: Int
    fileprivate let records: [Entry]
    fileprivate let lists: [ListEntry]
    public var recordCount: Int { records.count }
    public var listCount: Int { lists.count }
    fileprivate struct Key: Codable, Hashable {
        let source: String
        let externalID: String
        init(_ record: LocalRecord) { source = record.source; externalID = record.externalID }
    }
    fileprivate struct Entry: Codable {
        let source: String
        let externalID: String
        let title: String
        let category: ReferenceCategory
        let summary: String
        let favorite: Bool
        let status: RecordStatus
        let note: String
        func record() throws -> LocalRecord { try LocalRecord(source:source,externalID:externalID,title:title) }
        func info() throws -> ReferenceInfo { try ReferenceInfo(category:category,summary:summary) }
    }
    fileprivate struct ListEntry: Codable {
        let name: String
        let members: [Key]
    }
    fileprivate init(records:[Entry],lists:[ListEntry]) {
        version = 1; self.records = records; self.lists = lists
    }
    fileprivate func validate() throws {
        guard version == 1, records.count <= 500, lists.count <= 100 else { throw CatalogError.invalidImport }
        var keys = Set<Key>()
        for row in records {
            let record = try row.record()
            _ = try row.info()
            guard keys.insert(Key(record)).inserted, row.note.unicodeScalars.count <= 4000,
                  !row.note.contains("\0") else { throw CatalogError.invalidImport }
        }
        var memberships = 0
        for list in lists {
            guard !list.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                  list.name.unicodeScalars.count <= 100, !list.name.contains("\0"),
                  list.members.count <= 500, Set(list.members).count == list.members.count,
                  list.members.allSatisfy({ keys.contains($0) }) else { throw CatalogError.invalidImport }
            memberships += list.members.count
            guard memberships <= 10000 else { throw CatalogError.invalidImport }
        }
    }
    public func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(self)
        guard data.count <= Self.maxBytes else { throw CatalogError.invalidImport }
        return data
    }
    public static func parse(_ data:Data) throws -> Self {
        guard (1...maxBytes).contains(data.count) else { throw CatalogError.invalidImport }
        let result = try JSONDecoder().decode(Self.self,from:data)
        try result.validate()
        return result
    }
}
extension LocalCatalog {
    public func privateBackup() throws -> PrivateLibraryBackup {
        try execute("BEGIN")
        do {
            let total = try count()
            guard total <= 500, try integer("SELECT count(*) FROM local_lists") <= 100,
                  try integer("SELECT count(*) FROM local_list_items") <= 10000 else { throw CatalogError.invalidLimit }
            var entries: [PrivateLibraryBackup.Entry] = []
            for offset in stride(from:0,to:total,by:100) {
                for record in try records(limit:100,offset:offset) {
                    let info = try referenceInfo(for:record)
                    let personal = try state(for:record)
                    entries.append(.init(source:record.source,externalID:record.externalID,title:record.title,
                         category:info.category,summary:info.summary,favorite:personal.favorite,status:personal.status,note:personal.note))
                }
            }
            var groups: [PrivateLibraryBackup.ListEntry] = []
            for list in try lists() {
                var members: [PrivateLibraryBackup.Key] = []
                for offset in stride(from:0,to:total,by:100) {
                    members += try self.members(of:list,limit:100,offset:offset).map(PrivateLibraryBackup.Key.init)
                }
                groups.append(.init(name:list.name,members:members))
            }
            let snapshot = PrivateLibraryBackup(records:entries,lists:groups)
            try snapshot.validate()
            try execute("COMMIT")
            return snapshot
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// Explicit restore only into an empty library. No destructive replacement or merge.
    public func restorePrivateBackup(_ backup: PrivateLibraryBackup) throws {
        try backup.validate()
        try execute("BEGIN IMMEDIATE")
        do {
            guard try count() == 0, try integer("SELECT count(*) FROM local_lists") == 0 else {
                throw CatalogError.conflict
            }
            var restored: [PrivateLibraryBackup.Key:LocalRecord] = [:]
            for row in backup.records {
                let record = try row.record()
                guard try add(record) else { throw CatalogError.conflict }
                try setReferenceInfo(record,info:row.info(),expected:ReferenceInfo())
                try setFavorite(record,enabled:row.favorite)
                try setStatus(record,status:row.status)
                try setNote(record,note:row.note,expected:"")
                restored[.init(record)] = record
            }
            for group in backup.lists {
                let list = try createList(name:group.name)
                for key in group.members {
                    guard let record = restored[key] else { throw CatalogError.invalidImport }
                    try addToList(record,list:list)
                }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }
}
