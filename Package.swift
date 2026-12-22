// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftGantt",
    platforms: [.iOS(.v17)],
    products: [.library(name: "SwiftGantt", targets: ["SwiftGantt"])],
    targets: [
        .target(name: "SwiftGantt"),
        .testTarget(name: "SwiftGanttTests", dependencies: ["SwiftGantt"])
    ]
)
