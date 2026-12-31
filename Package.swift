// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Sunpo",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        // サイズの表示。hassha と共有する
        .library(name: "SunpoHUD", targets: ["SunpoHUD"])
    ],
    targets: [
        .target(
            name: "SunpoHUD",
            path: "Sources/SunpoHUD"
        ),
        .executableTarget(
            name: "Sunpo",
            dependencies: ["SunpoHUD"],
            path: "Sources/Sunpo"
        ),
        .testTarget(
            name: "SunpoHUDTests",
            dependencies: ["SunpoHUD"],
            path: "Tests/SunpoHUDTests"
        )
    ]
)
