// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Profiles",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ProfilesCore"),
        .target(name: "ProfilesUI", dependencies: ["ProfilesCore"], resources: [.process("Resources")]),
        .target(name: "XCTest"),
        .executableTarget(name: "Profiles", dependencies: ["ProfilesCore", "ProfilesUI"]),
        // The shared-memory MCP server, shipped inside the app bundle.
        .executableTarget(name: "ProfilesMemoryMCP", dependencies: ["ProfilesCore"]),
        .executableTarget(name: "ProfilesCoreTests", dependencies: ["ProfilesCore", "XCTest"]),
        .executableTarget(name: "ProfilesSnapshotTests", dependencies: ["ProfilesCore", "ProfilesUI", "XCTest"]),
    ]
)
