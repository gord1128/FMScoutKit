// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FMScoutKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "FMScoutKit", targets: ["FMScoutKit"]),
        .executable(name: "fmscout", targets: ["fmscout"]),
    ],
    targets: [
        .target(name: "FMScoutKit"),
        .executableTarget(name: "fmscout", dependencies: ["FMScoutKit"]),
        .testTarget(name: "FMScoutKitTests", dependencies: ["FMScoutKit"]),
    ]
)
