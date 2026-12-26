// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WeatherChecker",
    platforms: [.macOS(.v14), .tvOS(.v17)],
    targets: [
        .target(name: "WeatherCore", resources: [.process("Sample.json")]),
        .testTarget(name: "WeatherCoreTests", dependencies: ["WeatherCore"])
    ]
)
