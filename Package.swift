// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KDrobo",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "KDrobo",
            path: "Sources/KDrobo"
        )
    ]
)
