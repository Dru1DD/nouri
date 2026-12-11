// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NerpaKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v18), .watchOS(.v11), .macOS(.v15)],
    products: [.library(name: "NerpaKit", targets: ["NerpaKit"])],
    targets: [
        .target(name: "NerpaKit", resources: [.process("Resources")]),
        .testTarget(name: "NerpaKitTests", dependencies: ["NerpaKit"]),
    ]
)
