// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BetterAccent",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "BetterAccent",
            targets: ["BetterAccent"]
        )
    ],
    targets: [
        .executableTarget(
            name: "BetterAccent",
            path: "Sources"
        )
    ]
)
