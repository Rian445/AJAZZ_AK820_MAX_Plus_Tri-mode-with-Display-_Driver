// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "AK820Control",
    platforms: [.macOS("14.2")],
    targets: [
        .executableTarget(
            name: "AK820Control",
            path: "Sources/AK820Control",
            linkerSettings: [
                .linkedFramework("IOKit"), .linkedFramework("ServiceManagement"),
                .linkedFramework("CoreAudio"), .linkedFramework("Accelerate"),
            ]
        )
    ]
)
