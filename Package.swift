// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Eloquent",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Eloquent",
            path: "Sources/Eloquent",
            linkerSettings: [
                .linkedFramework("Vision"),
                .linkedFramework("Carbon"),
                .linkedFramework("ScreenCaptureKit"),
            ]
        )
    ]
)
