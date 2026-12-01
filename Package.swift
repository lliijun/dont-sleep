// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DontSleep",
    platforms: [.macOS(.v13)],
    targets: [
        // 判断逻辑（纯逻辑，可测试）
        .target(name: "DontSleepCore"),
        // 菜单栏程序（和系统打交道）
        .executableTarget(name: "DontSleep", dependencies: ["DontSleepCore"]),
        .testTarget(name: "DontSleepCoreTests", dependencies: ["DontSleepCore"]),
    ]
)
