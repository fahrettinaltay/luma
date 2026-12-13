// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Luma",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "LumaCore", targets: ["LumaCore"]),
        .executable(name: "Luma", targets: ["Luma"])
    ],
    targets: [
        .target(
            name: "LumaCore",
            path: "Sources/LumaCore"
        ),
        .executableTarget(
            name: "Luma",
            dependencies: ["LumaCore"],
            path: "Sources/Luma"
        ),
        .testTarget(
            name: "LumaTests",
            dependencies: ["LumaCore"],
            path: "Tests/LumaTests"
        )
    ]
)
