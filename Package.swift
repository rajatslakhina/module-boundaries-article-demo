// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ModuleBoundaryKit",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        // Library only — the runnable app lives in Demo/Demo.xcodeproj,
        // never as a Swift Package executable target.
        .library(name: "ModuleBoundaryKit", targets: ["ModuleBoundaryKit"])
    ],
    targets: [
        .target(name: "ModuleBoundaryKit"),
        .testTarget(
            name: "ModuleBoundaryKitTests",
            dependencies: ["ModuleBoundaryKit"]
        )
    ]
)
