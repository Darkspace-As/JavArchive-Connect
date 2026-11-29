import Foundation
import CSQLite

public enum CatalogError: Error, Equatable {
    case invalidRecord, invalidLimit, unsupportedSchema, storageUnavailable, invalidImport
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
                    guard version == 1, try integer("PRAGMA application_id") == 1245922126 else {
                        throw CatalogError.unsupportedSchema
                    }
                    // Verify the expected projection can be prepared before exposing the store.
                    _ = try integer("SELECT count(*) FROM local_records")
                }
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

    public func records(query: String = "", limit: Int = 50, offset: Int = 0) throws -> [LocalRecord] {
        guard (1...100).contains(limit), (0...100000).contains(offset),
              query.unicodeScalars.count <= 200, !query.contains("\0") else { throw CatalogError.invalidLimit }
        let statement = try prepare("SELECT source, external_id, title FROM local_records WHERE (? = '' OR instr(lower(title), lower(?)) > 0 OR instr(lower(external_id), lower(?)) > 0) ORDER BY title, source, external_id LIMIT ? OFFSET ?")
        defer { sqlite3_finalize(statement) }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        for index in 1...3 {
            guard term.withCString({ sqlite3_bind_text(statement, Int32(index), $0, -1, Self.transient) }) == SQLITE_OK else { throw CatalogError.storageUnavailable }
        }
        guard sqlite3_bind_int(statement, 4, Int32(limit)) == SQLITE_OK,
              sqlite3_bind_int(statement, 5, Int32(offset)) == SQLITE_OK else { throw CatalogError.storageUnavailable }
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
