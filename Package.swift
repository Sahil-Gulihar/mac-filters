// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacSnap",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "MacSnapCore", targets: ["MacSnapCore"]),
        .executable(name: "MacSnap", targets: ["MacSnapApp"]),
        .executable(name: "MacSnapExtension", targets: ["MacSnapExtension"]),
        .executable(name: "MacSnapPreview", targets: ["MacSnapPreview"]),
    ],
    dependencies: [
        // Explicit dependency so `swift test` works with Command Line Tools only
        // (system Testing.framework lacks usable _Testing_Foundation overlays for SPM).
        .package(url: "https://github.com/swiftlang/swift-testing.git", from: "6.0.0")
    ],
    targets: [
        .target(name: "MacSnapCore"),
        .target(
            name: "MacSnapPipeline",
            dependencies: ["MacSnapCore"],
            resources: [.copy("Filters")]
        ),
        .executableTarget(
            name: "MacSnapApp",
            dependencies: ["MacSnapCore", "MacSnapPipeline"],
            exclude: ["Info.plist", "MacSnap.entitlements"]
        ),
        .executableTarget(
            name: "MacSnapExtension",
            dependencies: ["MacSnapCore", "MacSnapPipeline"],
            exclude: ["Info.plist", "MacSnapExtension.entitlements"]
        ),
        .executableTarget(
            name: "MacSnapPreview",
            dependencies: ["MacSnapCore"],
            exclude: ["Info.plist"],
            resources: [.copy("Filters")]
        ),
        .testTarget(
            name: "MacSnapCoreTests",
            dependencies: [
                "MacSnapCore",
                .product(name: "Testing", package: "swift-testing"),
            ],
            resources: [.copy("Fixtures")]
        ),
    ]
)
