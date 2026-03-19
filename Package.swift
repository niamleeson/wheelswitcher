// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WheelSwitcher",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "WheelSwitcher",
            path: "Sources/WheelSwitcher",
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-sectcreate",
                              "-Xlinker", "__TEXT",
                              "-Xlinker", "__info_plist",
                              "-Xlinker", "Resources/Info.plist"])
            ]
        )
    ]
)
