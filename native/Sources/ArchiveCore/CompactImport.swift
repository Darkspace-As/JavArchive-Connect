import Foundation
import CoreFoundation

/// Compact, local-only exchange of authorized ordinary metadata.
/// No attachments, links, credentials, provider access or implicit persistence.
public enum CompactImport {
    public static let maxBytes = 524_288

    public static func parse(_ data: Data) throws -> [LocalRecord] {
        guard (1...maxBytes).contains(data.count),
              let object = try? JSONSerialization.jsonObject(with: data),
              let envelope = object as? [String: Any],
              Set(envelope.keys) == ["schema_version", "records"],
              let version = envelope["schema_version"] as? NSNumber,
              CFGetTypeID(version) != CFBooleanGetTypeID(), version.stringValue == "1",
              let rows = envelope["records"] as? [[String: Any]],
              (1...100).contains(rows.count) else { throw CatalogError.invalidImport }
        var records: [LocalRecord] = []
        var identities = Set<LocalRecord.Identity>()
        for row in rows {
            guard Set(row.keys) == ["source", "external_id", "title"],
                  let source = row["source"] as? String,
                  let externalID = row["external_id"] as? String,
                  let title = row["title"] as? String else { throw CatalogError.invalidImport }
            let record = try LocalRecord(source: source, externalID: externalID, title: title)
            guard identities.insert(record.id).inserted else { throw CatalogError.invalidImport }
            records.append(record)
        }
        return records
    }
}
