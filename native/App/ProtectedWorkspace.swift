import Foundation

enum ProtectedWorkspace {
    static func directory() throws -> URL {
        let dir = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
            .appendingPathComponent("JavConnectNative",isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,
            attributes:[.protectionKey:FileProtectionType.complete])
        try FileManager.default.setAttributes([.protectionKey:FileProtectionType.complete],ofItemAtPath:dir.path)
        // Existing databases and sidecars predate this policy.
        for name in ["native.sqlite","native.sqlite-journal","native.sqlite-wal","native.sqlite-shm"] {
            let url = dir.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath:url.path) {
                try FileManager.default.setAttributes([.protectionKey:FileProtectionType.complete],ofItemAtPath:url.path)
            }
        }
        return dir
    }

    /// Permanent local write guard. A pending receipt remains after an ambiguous
    /// response; there is no automatic retry or reset operation in this version.
    static func claim(_ digest: String) throws -> URL {
        let dir = try directory().appendingPathComponent("delivery-receipts",isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.protectionKey:FileProtectionType.complete])
        try FileManager.default.setAttributes([.protectionKey:FileProtectionType.complete],ofItemAtPath:dir.path)
        let path = dir.appendingPathComponent(digest+".json")
        let data = Data("{\"status\":\"pending\"}".utf8)
        try data.write(to:path,options:[.withoutOverwriting,.completeFileProtection])
        return path
    }

    static func finish(_ path: URL, page: UUID) throws {
        let data = try JSONSerialization.data(withJSONObject:["status":"created","page_id":page.uuidString])
        try data.write(to:path,options:[.atomic,.completeFileProtection])
    }

    struct Receipt: Identifiable {
        let id: String
        let status: String
        let pageID: String?
    }

    static func receipts() throws -> [Receipt] {
        let dir = try directory().appendingPathComponent("delivery-receipts", isDirectory: true)
        guard FileManager.default.fileExists(atPath: dir.path) else { return [] }
        let keys: Set<URLResourceKey> = [.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys))
        let candidates = files.compactMap { url -> (URL, Date)? in
            guard url.pathExtension == "json",
                  url.deletingPathExtension().lastPathComponent.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil,
                  let info = try? url.resourceValues(forKeys: keys),
                  info.isRegularFile == true, info.isSymbolicLink != true,
                  let size = info.fileSize, (1...4096).contains(size) else { return nil }
            return (url, info.contentModificationDate ?? .distantPast)
        }.sorted { $0.1 > $1.1 }
        return candidates.prefix(100).compactMap { url, _ in
            guard let bytes = try? Data(contentsOf: url), bytes.count <= 4096,
                  let obj = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any],
                  let status = obj["status"] as? String, ["pending","created"].contains(status) else { return nil }
            let page = (obj["page_id"] as? String).flatMap { UUID(uuidString: $0)?.uuidString }
            return Receipt(id: url.deletingPathExtension().lastPathComponent,
                           status: status == "created" && page != nil ? "created" : "pending", pageID: page)
        }
    }
}
