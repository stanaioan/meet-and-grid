// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PreflightProbe",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "PreflightProbe", path: "Sources/PreflightProbe")
    ]
)
