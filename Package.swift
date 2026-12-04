// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BuzzerKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "BuzzerKit", targets: ["BuzzerKit"])],
    targets: [
        .target(name: "BuzzerKit"),
        .testTarget(name: "BuzzerKitTests", dependencies: ["BuzzerKit"]),
    ]
)
