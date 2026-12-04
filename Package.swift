// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ImagePixelPicker",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "ImagePixelPicker", targets: ["ImagePixelPicker"])],
    targets: [
        .target(name: "PickerCore"),
        .executableTarget(name: "ImagePixelPicker", dependencies: ["PickerCore"]),
        .executableTarget(name: "PickerCoreChecks", dependencies: ["PickerCore"], path: "Tests")
    ]
)
