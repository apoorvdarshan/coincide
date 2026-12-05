// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CoincideCore",
    platforms: [.macOS("26.0")],
    products: [.library(name: "CoincideCore", targets: ["CoincideCore"])],
    targets: [
        .target(name: "CoincideCore"),
        .executableTarget(name: "coincide-check", dependencies: ["CoincideCore"]),
        .testTarget(name: "CoincideCoreTests", dependencies: ["CoincideCore"]),
    ]
)
