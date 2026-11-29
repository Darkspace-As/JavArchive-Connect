import Foundation
#if canImport(UIKit)
import UIKit
#endif

public struct CatalogBrowsingHistoryEntry: Equatable, Identifiable, Sendable {
    public let identity: CatalogItemIdentity
    public let title: String
    public let visitedAt: Date

    public var id: String { "\(identity.sourceID):\(identity.value)" }

    fileprivate init(identity: CatalogItemIdentity, title: String, visitedAt: Date) {
        self.identity = identity
        self.title = title
        self.visitedAt = visitedAt
    }
}

/// Opt-in local history, stored outside SQLite and excluded from device backups.
/// Disabling history stops future writes but preserves existing entries until cleared.
public actor CatalogBrowsingHistoryStore {
    private struct StoredEntry: Codable {
        let sourceID: String
        let itemID: String
        let title: String
        let visitedAt: Date
    }

    private static let maximumEntries = 500
    private let fileURL: URL
    private let defaults: UserDefaults
    private let enabledKey: String

    public init(fileURL: URL? = nil, defaults: UserDefaults = .standard,
                enabledKey: String = "catalogBrowsingHistory.enabled") {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        self.defaults = defaults
        self.enabledKey = enabledKey
    }

    public func isEnabled() -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? false
    }

    public func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: enabledKey)
    }

    public func entries() throws -> [CatalogBrowsingHistoryEntry] {
        try readEntries()
    }

    public func record(identity: CatalogItemIdentity, title: String, at date: Date = Date()) throws {
        guard isEnabled() else { return }
        guard (1...500).contains(title.unicodeScalars.count), !title.contains("\0"),
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OnlineCatalogFailure.invalidResponse
        }

        var values = try readEntries()
        values.removeAll { $0.identity == identity }
        values.insert(CatalogBrowsingHistoryEntry(identity: identity, title: title, visitedAt: date), at: 0)
        try writeEntries(Array(values.prefix(Self.maximumEntries)))
    }

    public func clear() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }

    private func readEntries() throws -> [CatalogBrowsingHistoryEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let stored = try JSONDecoder().decode([StoredEntry].self, from: Data(contentsOf: fileURL))
        let entries = stored.compactMap { value -> CatalogBrowsingHistoryEntry? in
            guard let identity = try? CatalogItemIdentity(sourceID: value.sourceID, value: value.itemID),
                  (1...500).contains(value.title.unicodeScalars.count), !value.title.contains("\0"),
                  !value.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return CatalogBrowsingHistoryEntry(identity: identity, title: value.title, visitedAt: value.visitedAt)
        }
        return entries.sorted { $0.visitedAt > $1.visitedAt }
    }

    private func writeEntries(_ entries: [CatalogBrowsingHistoryEntry]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let stored = entries.map {
            StoredEntry(sourceID: $0.identity.sourceID, itemID: $0.identity.value,
                        title: $0.title, visitedAt: $0.visitedAt)
        }
        let data = try JSONEncoder().encode(stored)
        try data.write(to: fileURL, options: .atomic)
        #if canImport(UIKit)
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: fileURL.path
        )
        #endif
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? fileURL.setResourceValues(resourceValues)
    }

    private static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("JavConnect/Footprints/history.json", isDirectory: false)
    }
}
