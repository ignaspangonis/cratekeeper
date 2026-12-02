// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Cratekeeper",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Cratekeeper", targets: ["Cratekeeper"]),
        .library(name: "CratekeeperCore", targets: ["CratekeeperCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sqlcipher/SQLCipher.swift", exact: "4.21.0"),
    ],
    targets: [
        .target(
            name: "CratekeeperCore",
            dependencies: [.product(name: "SQLCipher", package: "SQLCipher.swift")],
            cSettings: [.define("SQLITE_HAS_CODEC")]
        ),
        .executableTarget(name: "Cratekeeper", dependencies: ["CratekeeperCore"]),
        .testTarget(name: "CratekeeperCoreTests", dependencies: ["CratekeeperCore"]),
        .testTarget(name: "CratekeeperTests", dependencies: ["Cratekeeper", "CratekeeperCore"]),
    ],
    swiftLanguageModes: [.v5]
)
