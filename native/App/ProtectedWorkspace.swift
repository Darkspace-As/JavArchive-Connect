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
}
