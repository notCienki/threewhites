// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ThreeWhitesDesign",
    defaultLocalization: "pl",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ThreeWhitesDesign", targets: ["ThreeWhitesDesign"]),
        .executable(name: "brand-render", targets: ["BrandRender"])
    ],
    targets: [
        .target(name: "ThreeWhitesDesign", resources: [.process("Resources")]),
        .executableTarget(name: "BrandRender", dependencies: ["ThreeWhitesDesign"]),
        .testTarget(name: "ThreeWhitesDesignTests", dependencies: ["ThreeWhitesDesign"])
    ]
)
