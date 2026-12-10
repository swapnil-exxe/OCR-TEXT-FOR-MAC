// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SniperHAT",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SniperHAT", targets: ["SniperHAT"])
    ],
    targets: [
        .executableTarget(
            name: "SniperHAT",
            path: "Sources/SniperHAT",
            resources: [
                .copy("Resources/LiquidGlass"),
                .process("Resources/capture_success.mp3"),
                .process("Resources/README.txt")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Vision"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("CoreImage"),
                .linkedFramework("WebKit")
            ]
        ),
        .testTarget(
            name: "SniperHATTests",
            dependencies: ["SniperHAT"],
            path: "Tests/SniperHATTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
