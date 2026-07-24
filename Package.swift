// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "BetterAccent",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "BetterAccent",
            path: "Sources/BetterAccent",
            resources: [
                .copy("Resources/Presets")
            ],
            swiftSettings: [
                .define("DEBUG", .when(configuration: .debug))
            ]
        )
    ]
)
