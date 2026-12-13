// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "KoofrHubMacOS",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "KoofrHubMacOS", targets: ["KoofrHubMacOS"])
    ],
    targets: [
        .executableTarget(
            name: "KoofrHubMacOS",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "KoofrHubMacOSTests",
            dependencies: ["KoofrHubMacOS"]
        )
    ]
)
