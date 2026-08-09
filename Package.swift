// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FMScoutKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "FMScoutKit", targets: ["FMScoutKit"]),
        .executable(name: "fmscout", targets: ["fmscout"]),
        .executable(name: "fmadvisor-spike", targets: ["fmadvisor-spike"]),
    ],
    targets: [
        .target(name: "FMScoutKit"),
        .executableTarget(name: "fmscout", dependencies: ["FMScoutKit"]),
        // 온디바이스 모델은 macOS 26+ 에서만 존재하므로 스파이크만 따로 올려 둔다.
        .executableTarget(name: "fmadvisor-spike", dependencies: ["FMScoutKit"]),
        .testTarget(name: "FMScoutKitTests", dependencies: ["FMScoutKit"]),
    ]
)
