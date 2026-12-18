// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "TapeLabel",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .executable(name: "TapeLabel", targets: ["TapeLabel"]),
        .library(name: "LetraTagKit", targets: ["LetraTagKit"]),
    ],
    targets: [
        // Pure protocol + label model + renderer. No Bluetooth, fully unit-testable.
        .target(name: "LetraTagKit", resources: [.process("Resources")]),
        // SwiftUI app + CoreBluetooth transport.
        .executableTarget(name: "TapeLabel", dependencies: ["LetraTagKit"]),
        .testTarget(name: "LetraTagKitTests", dependencies: ["LetraTagKit"], resources: [.copy("Fixtures")]),
    ]
)
