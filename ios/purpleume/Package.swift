// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "purpleume",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "purpleume", targets: ["purpleume"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        // Keep it the published version of the native SDK.
        .package(url: "https://github.com/purple-computer/purpleume-ios-sdk.git", exact: "0.1.0-beta.6"),
    ],
    targets: [
        .target(
            name: "purpleume",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "PurpleumeRTC", package: "purpleume-ios-sdk"),
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
