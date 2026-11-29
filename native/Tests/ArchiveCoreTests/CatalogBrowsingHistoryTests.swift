import Foundation
import XCTest
@testable import ArchiveCore

final class CatalogBrowsingHistoryTests: XCTestCase {
    func testHistoryIsOptInAndDoesNotWriteWhileDisabled() async throws {
        let (store, file, suite) = makeStore()
        defer { removeTestData(file: file, suite: suite) }
        let identity = try CatalogItemIdentity(sourceID: "fixture", value: "ITEM-1")

        let enabled = await store.isEnabled()
        XCTAssertFalse(enabled)
        try await store.record(identity: identity, title: "Synthetic title", at: Date(timeIntervalSince1970: 10))

        let entries = try await store.entries()
        XCTAssertTrue(entries.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testHistoryOrdersRecentVisitsAndDisableStopsRecordingUntilExplicitClear() async throws {
        let (store, file, suite) = makeStore()
        defer { removeTestData(file: file, suite: suite) }
        let first = try CatalogItemIdentity(sourceID: "fixture", value: "ITEM-1")
        let second = try CatalogItemIdentity(sourceID: "fixture", value: "ITEM-2")
        let third = try CatalogItemIdentity(sourceID: "fixture", value: "ITEM-3")

        await store.setEnabled(true)
        try await store.record(identity: first, title: "First", at: Date(timeIntervalSince1970: 20))
        try await store.record(identity: second, title: "Second", at: Date(timeIntervalSince1970: 30))
        try await store.record(identity: first, title: "First revisited", at: Date(timeIntervalSince1970: 40))

        let ordered = try await store.entries()
        XCTAssertEqual(ordered.map(\.identity), [first, second])
        XCTAssertEqual(ordered.map(\.title), ["First revisited", "Second"])
        XCTAssertEqual(ordered.map(\.visitedAt), [Date(timeIntervalSince1970: 40), Date(timeIntervalSince1970: 30)])

        await store.setEnabled(false)
        try await store.record(identity: third, title: "Should not be recorded", at: Date(timeIntervalSince1970: 50))
        let retained = try await store.entries()
        XCTAssertEqual(retained.count, 2)

        try await store.clear()
        let cleared = try await store.entries()
        XCTAssertTrue(cleared.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testBrowsingHistoryIsSeparateFromPrivateSQLite() async throws {
        let (store, file, suite) = makeStore()
        defer { removeTestData(file: file, suite: suite) }
        let databaseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("JavConnect-History-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: databaseDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: databaseDirectory) }

        let database = try LocalCatalog(file: databaseDirectory.appendingPathComponent("private.sqlite"))
        let privateRecord = try LocalRecord(source: "manual", externalID: "PRIVATE-1", title: "Private record")
        _ = try database.add(privateRecord)
        let onlineIdentity = try CatalogItemIdentity(sourceID: "fixture", value: "ONLINE-1")
        await store.setEnabled(true)
        try await store.record(identity: onlineIdentity, title: "Visited online item",
                               at: Date(timeIntervalSince1970: 60))

        XCTAssertEqual(try database.count(), 1)
        XCTAssertEqual(try database.records(query: "PRIVATE-1").map(\.title), ["Private record"])
        let history = try await store.entries()
        XCTAssertEqual(history.map(\.title), ["Visited online item"])
    }

    private func makeStore() -> (CatalogBrowsingHistoryStore, URL, String) {
        let suite = "JavConnectHistoryTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("JavConnect-History-\(UUID().uuidString)", isDirectory: true)
        let file = directory.appendingPathComponent("history.json")
        return (CatalogBrowsingHistoryStore(fileURL: file, defaults: defaults), file, suite)
    }

    private func removeTestData(file: URL, suite: String) {
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }
}
