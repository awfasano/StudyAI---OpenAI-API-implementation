// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "StudySpatialCore",
    platforms: [.macOS(.v13), .visionOS("2.0")],
    products: [.library(name: "StudySpatialCore", targets: ["StudySpatialCore"])],
    targets: [
        .target(name: "StudySpatialCore"),
        .testTarget(name: "StudySpatialCoreTests", dependencies: ["StudySpatialCore"])
    ]
)
