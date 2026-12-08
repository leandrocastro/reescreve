// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Reescreve",
    platforms: [.macOS(.v13)],
    targets: [
        // Everything that can be tested without a running app.
        .target(name: "ReescreveCore"),
        .executableTarget(name: "Reescreve", dependencies: ["ReescreveCore"]),
        .testTarget(name: "ReescreveCoreTests", dependencies: ["ReescreveCore"]),
    ]
)
