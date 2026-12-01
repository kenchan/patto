// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Clipstack",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "Clipstack")
    ]
)
