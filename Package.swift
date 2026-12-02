// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Interphase",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "Interphase", targets: ["Interphase"])
    ],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts.git", exact: "3.1.0")
    ],
    targets: [
        .target(name: "InterphaseCore"),
        .executableTarget(
            name: "Interphase",
            dependencies: [
                "InterphaseCore",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")
            ]
        ),
        .testTarget(name: "InterphaseCoreTests", dependencies: ["InterphaseCore"])
    ]
)
