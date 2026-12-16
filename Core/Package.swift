// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SpamCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "SpamCore", targets: ["SpamCore"])],
    targets: [
        .target(name: "SpamCore"),
        .testTarget(name: "SpamCoreTests", dependencies: ["SpamCore"]),
    ]
)
