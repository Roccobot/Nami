// swift-tools-version:5.9
// NamiConvert: batch conversion module of Nami (macOS only, Apple silicon).
// License: GPL-3.0-or-later.

import PackageDescription

let strictSettings: [SwiftSetting] = []

// Third-party code copied as it is: its warnings are not fixed here, so they are silenced
// only for the library in Vendor. The Swift code of the module has no warnings.
// Note: unsafeFlags are fine for root packages or local (path) dependencies, which is how Nami uses it.
let quietVendor: [CSetting] = [.unsafeFlags(["-w"])]
let quietVendorCXX: [CXXSetting] = [.unsafeFlags(["-w"])]

let package = Package(
    name: "NamiConvert",
    defaultLocalization: "en",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "NamiConvertCore", targets: ["NamiConvertCore"]),
        .library(name: "NamiConvertUI", targets: ["NamiConvertUI"]),
        // Optional: a small demo app that shows the window on its own.
        .executable(name: "NamiConvertDemo", targets: ["NamiConvertDemo"])
    ],
    dependencies: [
        // libwebp (Google, BSD-3-Clause) as a Swift package: still and animated WebP encoding.
        // Nami links this same package through SDWebImageWebPCoder, and one program holds one copy
        // of a C library: a second one here would give duplicate symbols.
        .package(url: "https://github.com/SDWebImage/libwebp-Xcode.git", exact: "1.6.0")
    ],
    targets: [
        // libjxl 0.13.0 (BSD-3-Clause) with highway (Apache-2.0), brotli (MIT) and skcms (BSD-3-Clause).
        // Sources in Vendor/CJXL; only the library, without tools or tests.
        .target(
            name: "CJXL",
            path: "Vendor/CJXL",
            exclude: ["licenses"],
            publicHeadersPath: "lib/include",
            cSettings: [.headerSearchPath("third_party/brotli/c/include")] + quietVendor,
            cxxSettings: [
                .headerSearchPath("."),
                .headerSearchPath("third_party/highway"),
                .headerSearchPath("third_party/brotli/c/include"),
                .headerSearchPath("third_party/skcms"),
                .define("JXL_INTERNAL_LIBRARY_BUILD"),
                .define("JXL_THREADS_INTERNAL_LIBRARY_BUILD"),
                .define("JXL_STATIC_DEFINE"),
                .define("JXL_CMS_STATIC_DEFINE"),
                .define("JXL_THREADS_STATIC_DEFINE"),
                .define("JPEGXL_ENABLE_SKCMS", to: "1"),
                .define("JPEGXL_ENABLE_BOXES", to: "1"),
                .define("JPEGXL_ENABLE_TRANSCODE_JPEG", to: "0")
            ] + quietVendorCXX
        ),
        .target(
            name: "NamiConvertCore",
            dependencies: ["CJXL", .product(name: "libwebp", package: "libwebp-Xcode")],
            resources: [.process("Resources")],
            swiftSettings: strictSettings
        ),
        .target(
            name: "NamiConvertUI",
            dependencies: ["NamiConvertCore"],
            resources: [.process("Resources")],
            swiftSettings: strictSettings
        ),
        .executableTarget(
            name: "NamiConvertDemo",
            dependencies: ["NamiConvertCore", "NamiConvertUI"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "NamiConvertCoreTests",
            dependencies: ["NamiConvertCore", "CJXL"]
        ),
        .testTarget(
            name: "NamiConvertUITests",
            dependencies: ["NamiConvertUI", "NamiConvertCore"]
        )
    ],
    swiftLanguageVersions: [.v5],
    cxxLanguageStandard: .cxx17
)
