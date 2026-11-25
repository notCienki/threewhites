// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ThreeWhitesKit",
    defaultLocalization: "pl",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ThreeWhitesKit", targets: ["ThreeWhitesKit"])
    ],
    targets: [
        .target(name: "ThreeWhitesKit", resources: [.process("Resources")]),
        .testTarget(
            name: "ThreeWhitesKitTests",
            dependencies: ["ThreeWhitesKit"],
            resources: [.copy("Fixtures")]
        )
    ]
)
