// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "JavConnectNative",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "ArchiveCore", targets: ["ArchiveCore"])],
    targets: [
        .systemLibrary(name: "CSQLite", pkgConfig: "sqlite3", providers: [.apt(["libsqlite3-dev"])]),
        .target(name: "ArchiveCore", dependencies: ["CSQLite"]),
        .testTarget(name: "ArchiveCoreTests", dependencies: ["ArchiveCore", "CSQLite"])
    ]
)
