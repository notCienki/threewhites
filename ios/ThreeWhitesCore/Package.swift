// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ThreeWhitesCore",
    defaultLocalization: "pl",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ThreeWhitesCore", targets: ["ThreeWhitesCore"])
    ],
    dependencies: [
        .package(path: "../ThreeWhitesKit"),
        .package(path: "../ThreeWhitesDesign")
    ],
    targets: [
        .target(
            name: "ThreeWhitesCore",
            dependencies: [
                .product(name: "ThreeWhitesKit", package: "ThreeWhitesKit"),
                .product(name: "ThreeWhitesDesign", package: "ThreeWhitesDesign")
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "ThreeWhitesCoreTests",
            dependencies: ["ThreeWhitesCore", .product(name: "ThreeWhitesKit", package: "ThreeWhitesKit")]
        )
    ]
)
