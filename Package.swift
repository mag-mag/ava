// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Ava",
    platforms: [
        .macOS("26.0")
    ],
    products: [
        .executable(name: "Ava", targets: ["Ava"])
    ],
    targets: [
        .systemLibrary(
            name: "CTinyASR",
            path: "Sources/CTinyASR"
        ),
        .executableTarget(
            name: "Ava",
            dependencies: ["CTinyASR"],
            path: "Sources/Ava",
            linkerSettings: [
                .unsafeFlags(["-LVendor/lib", "-ltinyasr"]),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Accelerate"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        )
    ]
)
