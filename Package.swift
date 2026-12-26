// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GhostMenu",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.9.6"),
    ],
    targets: [
        // Pure layout rules, kept apart from AppKit state so they can be checked in CI.
        .target(name: "MenuBarCore"),
        .executableTarget(
            name: "GhostMenu",
            dependencies: ["MenuBarCore", .product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .executableTarget(name: "MenuBarChecks", dependencies: ["MenuBarCore"], path: "tests/Checks"),
    ]
)
