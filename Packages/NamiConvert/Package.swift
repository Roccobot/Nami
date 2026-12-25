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

// The encoders with more options are compiled for speed also in a debug build: without it they take
// minutes for a photograph. Every Mac with Apple silicon runs the instructions of the M1.
let fast = ["-w", "-O3", "-DNDEBUG", "-mcpu=apple-m1"]

/// x265 for a depth: the code is the same, and each depth has its own names.
func x265(depth: Int, namespace: String, defines: [CXXSetting]) -> [CXXSetting] {
    defines + [
        .define("X265_NS", to: namespace), .define("X265_DEPTH", to: "\(depth)"), .define("X265_VERSION", to: "4.2"),
        .define("HIGH_BIT_DEPTH", to: depth > 8 ? "1" : "0"), .define("X265_ARCH_ARM64", to: "1"), .define("MACOS", to: "1"),
        .define("ENABLE_ASSEMBLY", to: "1"), .define("HAVE_NEON", to: "1"), .define("HAVE_NEON_DOTPROD", to: "1"),
        .define("AARCH64_RUNTIME_CPU_DETECT", to: "1"), .define("AUTO_VECTORIZE", to: "1"), .define("PIC"),
        .define("HAVE_INT_TYPES_H", to: "1"), .define("HAVE_STRTOK_R", to: "1"), .define("__STDC_LIMIT_MACROS", to: "1"),
        .unsafeFlags(fast + ["-ffast-math", "-Wno-register", "-fno-exceptions", "-flax-vector-conversions=none"])
    ]
}

/// The assembly of x265, which only reads these definitions.
func x265Assembly(depth: Int, namespace: String) -> [CSetting] {
    [.define("X265_NS", to: namespace), .define("BIT_DEPTH", to: "\(depth)"), .define("HIGH_BIT_DEPTH", to: depth > 8 ? "1" : "0"),
     .define("PIC"), .unsafeFlags(["-w", "-mcpu=apple-m1"])]
}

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
        // jpegli (BSD-3-Clause), with the Highway of CJXL.
        .target(
            name: "CJPEGLI",
            dependencies: ["CJXL"],
            path: "Vendor/CJPEGLI",
            exclude: ["licenses"],
            publicHeadersPath: "include",
            cxxSettings: [.headerSearchPath("."), .headerSearchPath("../CJXL/third_party/highway"), .unsafeFlags(fast)]
        ),
        // libpng (libpng-2.0), with the zlib of macOS.
        .target(
            name: "CPNG",
            path: "Vendor/CPNG",
            exclude: ["licenses"],
            publicHeadersPath: "include",
            cSettings: [.headerSearchPath("."), .unsafeFlags(fast)],
            linkerSettings: [.linkedLibrary("z")]
        ),
        // libaom (BSD-2-Clause): only the encoder.
        .target(
            name: "CAOM",
            path: "Vendor/CAOM",
            exclude: ["licenses"],
            publicHeadersPath: "include",
            cSettings: [.headerSearchPath("."), .unsafeFlags(fast + ["-flax-vector-conversions=none"])],
            cxxSettings: [.headerSearchPath("."), .unsafeFlags(fast)]
        ),
        // libavif (BSD-2-Clause), which writes through libaom.
        .target(
            name: "CAVIF",
            dependencies: ["CAOM"],
            path: "Vendor/CAVIF",
            exclude: ["licenses"],
            publicHeadersPath: "include",
            cSettings: [.headerSearchPath("third_party/libyuv/include"), .define("AVIF_CODEC_AOM", to: "1"),
                        .define("AVIF_CODEC_AOM_ENCODE", to: "1"), .unsafeFlags(fast)]
        ),
        // x265 (GPL-2.0-or-later), for 8 and 10 bits per channel.
        .target(
            name: "CX265",
            dependencies: ["CX265Deep"],
            path: "Vendor/CX265",
            exclude: ["licenses"],
            publicHeadersPath: "include",
            cSettings: x265Assembly(depth: 8, namespace: "x265"),
            cxxSettings: x265(depth: 8, namespace: "x265", defines: [
                .headerSearchPath("."), .headerSearchPath("common"), .headerSearchPath("encoder"),
                .define("EXPORT_C_API", to: "1"), .define("LINKED_10BIT", to: "1")])
        ),
        .target(
            name: "CX265Deep",
            path: "Vendor/CX265Deep",
            publicHeadersPath: "include",
            cSettings: x265Assembly(depth: 10, namespace: "x265_10bit"),
            cxxSettings: x265(depth: 10, namespace: "x265_10bit", defines: [
                .headerSearchPath("../CX265"), .headerSearchPath("../CX265/include"), .headerSearchPath("../CX265/common"),
                .headerSearchPath("../CX265/encoder"), .define("EXPORT_C_API", to: "0")])
        ),
        // libheif (LGPL-3.0-or-later), which writes through x265.
        .target(
            name: "CHEIF",
            dependencies: ["CX265"],
            path: "Vendor/CHEIF",
            exclude: ["licenses"],
            publicHeadersPath: "include",
            cxxSettings: [.headerSearchPath("."), .headerSearchPath("libheif"), .headerSearchPath("libheif/api"),
                          .headerSearchPath("include/libheif"), .define("HAVE_X265", to: "1"), .define("HAVE_BIT"),
                          .define("HAVE_UNISTD_H"), .define("IS_BIG_ENDIAN", to: "0"), .define("LIBHEIF_STATIC_BUILD"),
                          .define("ENABLE_MULTITHREADING_SUPPORT", to: "1"), .define("ENABLE_PARALLEL_TILE_DECODING", to: "1"),
                          .unsafeFlags(fast + ["-std=c++20"])]
        ),
        // One C function for each of the encoders above.
        .target(
            name: "CEncoders",
            dependencies: ["CJPEGLI", "CPNG", "CAVIF", "CHEIF"],
            cxxSettings: [.headerSearchPath("../../Vendor/CJPEGLI")]
        ),
        .target(
            name: "NamiConvertCore",
            dependencies: ["CJXL", "CEncoders", .product(name: "libwebp", package: "libwebp-Xcode")],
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
