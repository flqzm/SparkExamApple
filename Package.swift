// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SparkExamApple",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v26),
        .iOS(.v26)
    ],
    products: [
        .library(
            name: "SparkExamCore",
            targets: ["SparkExamCore"]
        ),
        .executable(
            name: "SparkExamApple",
            targets: ["SparkExamApple"]
        )
    ],
    targets: [
        .target(
            name: "SparkExamCore",
            path: "Sources/SparkExamCore",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("WebKit"),
                .linkedFramework("PaperKit"),
                .linkedFramework("PencilKit"),
                .linkedFramework("Vision"),
                .linkedFramework("VisionKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("NaturalLanguage"),
                .linkedFramework("AppKit", .when(platforms: [.macOS])),
                .linkedFramework("UIKit", .when(platforms: [.iOS]))
            ]
        ),
        .executableTarget(
            name: "SparkExamApple",
            dependencies: ["SparkExamCore"],
            path: "Sources/SparkExamApp"
        )
    ]
)
