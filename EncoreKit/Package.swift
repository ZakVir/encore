// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "EncoreKit",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "EncoreKit", targets: ["EncoreKit"]),
        .executable(name: "encore", targets: ["encore"]),
    ],
    targets: [
        .target(
            name: "EncoreKit",
            resources: [.process("Resources")]
        ),
        .executableTarget(name: "encore", dependencies: ["EncoreKit"]),
        .testTarget(name: "EncoreKitTests", dependencies: ["EncoreKit"]),
    ]
)
