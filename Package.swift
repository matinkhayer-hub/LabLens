// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LabLens",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "LabLensCore",
            targets: ["LabLensCore"]
        )
    ],
    targets: [
        .target(
            name: "LabLensCore",
            path: "LabLens",
            exclude: [
                "LabLensApp.swift",
                "Info.plist",
                "Assets.xcassets",
                "Views",
                "Services/DocumentImportService.swift",
                "Services/LabStore.swift",
                "Helpers"
            ],
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "LabLensCoreTests",
            dependencies: ["LabLensCore"],
            path: "Tests/LabLensCoreTests"
        )
    ]
)
