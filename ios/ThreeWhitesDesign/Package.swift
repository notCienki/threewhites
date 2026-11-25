// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ThreeWhitesDesign",
    defaultLocalization: "pl",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ThreeWhitesDesign", targets: ["ThreeWhitesDesign"])
    ],
    targets: [
        .target(name: "ThreeWhitesDesign", resources: [.process("Resources")]),
        .testTarget(name: "ThreeWhitesDesignTests", dependencies: ["ThreeWhitesDesign"])
    ]
)
