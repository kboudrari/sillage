// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Sillage",
    platforms: [.macOS("14.2")],
    targets: [
        .target(name: "AudioBridge", linkerSettings: [
            .linkedFramework("AudioUnit"), .linkedFramework("CoreAudio"),
            .linkedFramework("Foundation")
        ]),
        .executableTarget(name: "Sillage", dependencies: ["AudioBridge"])
    ],
    cxxLanguageStandard: .cxx17
)
