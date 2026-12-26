// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CaltrackCore",
    platforms: [.iOS("27.0"), .macOS(.v15)],
    products: [.library(name: "CaltrackCore", targets: ["CaltrackCore"])],
    targets: [
        .target(name: "CaltrackCore", resources: [.process("Resources")]),
        .testTarget(name: "CaltrackCoreTests", dependencies: ["CaltrackCore"], resources: [.copy("Fixtures")]),
    ]
)
