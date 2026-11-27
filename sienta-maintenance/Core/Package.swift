// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SientaMaintenanceCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SientaMaintenanceCore", targets: ["SientaMaintenanceCore"]),
    ],
    targets: [
        .target(name: "SientaMaintenanceCore"),
        .testTarget(name: "SientaMaintenanceCoreTests", dependencies: ["SientaMaintenanceCore"]),
    ]
)
