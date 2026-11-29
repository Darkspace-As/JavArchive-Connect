import Foundation

/// A value-only mapping for an explicitly requested online-to-private save.
/// Creating this value never writes to SQLite; callers must invoke LocalCatalog's
/// explicit addReference operation after the user chooses to save.
public struct OnlineCatalogLocalReference {
    public let record: LocalRecord
    public let info: ReferenceInfo

    public init(item: OnlineCatalogItem) throws {
        record = try LocalRecord(
            source: item.identity.sourceID,
            externalID: item.identity.value,
            title: item.title
        )

        let duration = item.durationSeconds.map { seconds in
            let minutes = seconds / 60
            let remainingSeconds = seconds % 60
            return remainingSeconds == 0
                ? "\(minutes) 分钟"
                : "\(minutes) 分 \(remainingSeconds) 秒"
        }
        let details = [
            item.code,
            item.releaseDate,
            duration,
            item.score.map { "评分 \($0)" }
        ]
        .compactMap { $0 }
        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        info = try ReferenceInfo(category: .other, summary: details.joined(separator: " · "))
    }
}
