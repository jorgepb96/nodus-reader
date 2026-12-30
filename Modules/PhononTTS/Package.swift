// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ptts",
    // iOS 18 / macOS 15: the models are Core ML 8 programs. Apple silicon only; the Neural
    // Engine is what makes this fast.
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "ptts", targets: ["PhononTTS"]),
    ],
    targets: [
        // Gradium's PhononCore 0.10.2 rebuilt with ptts_export_coreml (on-device Core ML
        // export); source change and build script in engine/.
        .binaryTarget(
            name: "PhononCore",
            url: "https://github.com/jorgepb96/nodus-reader/releases/download/phononcore-0.10.2-nodus.1/PhononCore.xcframework.zip",
            checksum: "37712234ca93fca25a0e2aa9acf94fd43564f7bf80e09f535773c94b25764348"
        ),
        .target(
            name: "PhononTTS",
            dependencies: ["PhononCore"],
            linkerSettings: [
                .linkedFramework("CoreML"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("Accelerate"),
                .linkedFramework("AVFoundation"),
            ]
        ),
    ]
)
