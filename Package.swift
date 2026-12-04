// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "YTClient",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "YTClient",
            path: "Sources/YTClient",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "YTClientTests",
            dependencies: ["YTClient"],
            path: "Tests/YTClientTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
