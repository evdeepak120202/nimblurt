// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Nimblurt",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.0")
    ],
    targets: [
        .executableTarget(
            name: "Nimblurt",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        .testTarget(name: "NimblurtTests", dependencies: ["Nimblurt"]),
    ]
)
