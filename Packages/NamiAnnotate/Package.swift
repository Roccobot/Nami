// swift-tools-version:5.9
// NamiAnnotate: the image editor of Nami (macOS only, Apple silicon).
// License: GPL-3.0-or-later. The fonts in Resources/Fonts have the SIL Open Font License 1.1.

import PackageDescription

let package = Package(
    name: "NamiAnnotate",
    defaultLocalization: "en",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "NamiAnnotateCore", targets: ["NamiAnnotateCore"]),
        .library(name: "NamiAnnotateUI", targets: ["NamiAnnotateUI"])
    ],
    dependencies: [
        // The engine that opens the originals, adjusts them and writes the copies. It also has the
        // one copy of libwebp of the app.
        .package(path: "../NamiConvert")
    ],
    targets: [
        .target(
            name: "NamiAnnotateCore",
            dependencies: [.product(name: "NamiConvertCore", package: "NamiConvert")],
            resources: [.copy("Resources/Fonts")]
        ),
        .target(
            name: "NamiAnnotateUI",
            dependencies: ["NamiAnnotateCore", .product(name: "NamiConvertCore", package: "NamiConvert"),
                           .product(name: "NamiConvertUI", package: "NamiConvert")],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "NamiAnnotateCoreTests",
            dependencies: ["NamiAnnotateCore", .product(name: "NamiConvertCore", package: "NamiConvert")]
        ),
        .testTarget(
            name: "NamiAnnotateUITests",
            dependencies: ["NamiAnnotateUI", "NamiAnnotateCore"]
        )
    ],
    swiftLanguageVersions: [.v5]
)
