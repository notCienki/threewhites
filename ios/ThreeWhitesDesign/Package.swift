// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ThreeWhitesDesign",
    defaultLocalization: "pl",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ThreeWhitesDesign", targets: ["ThreeWhitesDesign"]),
        .library(name: "ThreeWhitesDesignSamples", targets: ["ThreeWhitesDesignSamples"]),
        .executable(name: "brand-render", targets: ["BrandRender"])
    ],
    dependencies: [
        .package(path: "../ThreeWhitesKit")
    ],
    targets: [
        .target(
            name: "ThreeWhitesDesign",
            dependencies: [.product(name: "ThreeWhitesKit", package: "ThreeWhitesKit")],
            resources: [.process("Resources")]
        ),
        .target(
            name: "ThreeWhitesDesignSamples",
            dependencies: ["ThreeWhitesDesign", .product(name: "ThreeWhitesKit", package: "ThreeWhitesKit")]
        ),
        .executableTarget(
            name: "BrandRender",
            dependencies: ["ThreeWhitesDesign", "ThreeWhitesDesignSamples", .product(name: "ThreeWhitesKit", package: "ThreeWhitesKit")]
        ),
        .testTarget(
            name: "ThreeWhitesDesignTests",
            dependencies: ["ThreeWhitesDesign", .product(name: "ThreeWhitesKit", package: "ThreeWhitesKit")]
        )
    ]
)
