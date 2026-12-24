// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "BatteryDeath",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "BatteryDeathCore",
            targets: ["BatteryDeathCore"]
        ),
        .executable(
            name: "BatteryDeath",
            targets: ["BatteryDeath"]
        ),
    ],
    targets: [
        .target(
            name: "BatteryDeathCore",
            path: "Sources/BatteryDeathCore"
        ),
        .executableTarget(
            name: "BatteryDeath",
            dependencies: ["BatteryDeathCore"],
            path: "Sources/BatteryDeathApp"
        ),
        .testTarget(
            name: "BatteryDeathCoreTests",
            dependencies: ["BatteryDeathCore"],
            path: "Tests/BatteryDeathCoreTests"
        ),
    ]
)
