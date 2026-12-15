// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RemarkableExporter",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "RemarkableExporter",
            targets: ["RemarkableExporter"]
        )
    ],
    targets: [
        .executableTarget(
            name: "RemarkableExporter",
            path: "Sources/RemarkableExporter"
        ),
        .testTarget(
            name: "RemarkableExporterTests",
            dependencies: ["RemarkableExporter"],
            path: "Tests/RemarkableExporterTests"
        )
    ]
)
