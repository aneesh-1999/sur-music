// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AppleMusicClone",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "AppleMusicClone",
            targets: ["AppleMusicClone"]
        )
    ],
    targets: [
        .executableTarget(
            name: "AppleMusicClone",
            path: "Sources/AppleMusicClone"
        )
    ]
)
