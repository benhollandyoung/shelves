// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "YTClient",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.7.0"),
    ],
    targets: [
        .executableTarget(
            name: "YTClient",
            dependencies: [.product(name: "SwiftSoup", package: "SwiftSoup")],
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
