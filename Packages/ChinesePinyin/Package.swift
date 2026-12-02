// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ChinesePinyin",
    platforms: [.iOS(.v16), .macOS(.v14)],
    products: [.library(name: "ChinesePinyin", targets: ["ChinesePinyin"])],
    targets: [
        .binaryTarget(
            name: "RimeStatic",
            url: "https://github.com/ghostflyby/librime-xcframework/releases/download/1.18.0-pack.0.0.0/librime-static.xcframework.zip",
            checksum: "9abea526a506ca343bdd46faef76af7cd5281f545232057596b0b094e1486194"
        ),
        .target(name: "CRimeBridge", dependencies: ["RimeStatic"], linkerSettings: [.linkedLibrary("c++")]),
        .target(name: "ChinesePinyin", dependencies: ["CRimeBridge"], resources: [.copy("Resources/Rime"), .copy("Resources/Notices")]),
        .testTarget(name: "ChinesePinyinTests", dependencies: ["ChinesePinyin"])
    ]
)
