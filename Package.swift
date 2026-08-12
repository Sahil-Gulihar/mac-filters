// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacSnapCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "MacSnapCore", targets: ["MacSnapCore"])
    ],
    dependencies: [
        // Explicit dependency so `swift test` works with Command Line Tools only
        // (system Testing.framework lacks usable _Testing_Foundation overlays for SPM).
        .package(url: "https://github.com/swiftlang/swift-testing.git", from: "6.0.0")
    ],
    targets: [
        .target(name: "MacSnapCore"),
        .testTarget(
            name: "MacSnapCoreTests",
            dependencies: [
                "MacSnapCore",
                .product(name: "Testing", package: "swift-testing"),
            ],
            resources: [.copy("Fixtures")]
        )
    ]
)
