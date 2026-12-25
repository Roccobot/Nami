import XCTest
import CoreGraphics
import ImageIO
@testable import NamiConvertCore

/// The formats written by jpegli, libpng, libavif and libheif: every file is read back with ImageIO.
final class LibraryFormatTests: XCTestCase {
    static let formats: [OutputFormat] = [.jpegli, .libpng, .libavif, .libheif]

    private func image(_ url: URL) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }

    private func status(_ s: BatchSummary) -> String { String(describing: s.results.first?.status) }

    /// Mean difference of the samples of two images of the same size.
    private func difference(_ a: Fixture.Pixels, _ b: Fixture.Pixels) -> Double {
        guard a.width == b.width, a.height == b.height else { return .infinity }
        return zip(a.data, b.data).reduce(0.0) { $0 + Double(abs(Int($1.0) - Int($1.1))) } / Double(a.data.count)
    }

    /// Noise of every value: what a lossless format has to give back as it was.
    private func noise(_ width: Int, _ height: Int, bits: Int, alpha: Bool) -> CGImage {
        let channels = 4, count = width * height * channels
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state }
        let info = (alpha ? CGImageAlphaInfo.last : .noneSkipLast).rawValue
        let data: Data
        if bits == 16 {
            // The values a 10-bit file holds exactly: that is what lossless means for the deep originals.
            let v = (0..<count).map { i -> UInt16 in i % 4 == 3 && !alpha ? 65_535 : UInt16((Double(next() % 1024) * 65_535 / 1023).rounded()) }
            data = v.withUnsafeBytes { Data($0) }
        } else {
            data = Data((0..<count).map { i -> UInt8 in i % 4 == 3 && !alpha ? 255 : UInt8(next() & 0xFF) })
        }
        return CGImage(width: width, height: height, bitsPerComponent: bits, bitsPerPixel: bits * channels, bytesPerRow: width * channels * bits / 8,
                       space: Fixture.sRGB, bitmapInfo: CGBitmapInfo(rawValue: info | (bits == 16 ? CGBitmapInfo.byteOrder16Little.rawValue : 0)),
                       provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    /// The samples as they are, of 8 or 16 bits. With transparency the colors are premultiplied, in every image alike.
    private func samples(_ image: CGImage, bits: Int) -> [UInt16] {
        let w = image.width, h = image.height
        var out = [UInt16](repeating: 0, count: w * h * 4)
        let alpha = PixelExtractor.hasAlpha(image) ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast
        if bits == 16 {
            out.withUnsafeMutableBytes { b in
                let ctx = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 16, bytesPerRow: w * 8, space: Fixture.sRGB,
                                    bitmapInfo: alpha.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)!
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            return out
        }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { b in
            let ctx = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: Fixture.sRGB, bitmapInfo: alpha.rawValue)!
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return bytes.map(UInt16.init)
    }

    private func write(_ image: CGImage, _ format: OutputFormat, orientation: UInt32 = 1, dpi: Double = 0,
                       _ change: (inout FormatSettings) -> Void = { _ in }) throws -> CGImage {
        var settings = FormatSettings()
        change(&settings)
        let input = EncoderInput(frames: [image], delays: [], loopCount: 0, metadata: CGImageMetadataCreateMutable(), orientation: orientation, dpi: dpi)
        let data = try LibraryEncoder.encode(input, format: format, settings: settings, threads: 4)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, format.typeIdentifier)
        return try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), "\(format): ImageIO does not read the file")
    }

    // MARK: Every option

    func testEveryOptionGivesTheSamePicture() throws {
        for alpha in [false, true] {
            let original = Fixture.image(width: 161, height: 121, border: 6, alpha: alpha)
            let before = Fixture.pixels(original)
            func check(_ label: String, _ format: OutputFormat, _ limit: Double, _ change: (inout FormatSettings) -> Void) {
                do {
                    let after = Fixture.pixels(try write(original, format, change))
                    // A JPEG has no transparency: the pipeline puts the background, not the encoder.
                    if format == .jpegli && alpha { return }
                    let d = difference(before, after)
                    XCTAssertLessThan(d, limit, "\(format) \(label) alpha \(alpha)")
                } catch { XCTFail("\(format) \(label) alpha \(alpha): \(error)") }
            }
            if !alpha {
                for chroma in ChromaSubsampling.allCases { for progressive in [true, false] { for huffman in [true, false] { for adaptive in [true, false] {
                    check("\(chroma) \(progressive) \(huffman) \(adaptive)", .jpegli, 3) {
                        $0.jpegli.chroma = chroma; $0.jpegli.progressive = progressive
                        $0.jpegli.optimizeHuffman = huffman; $0.jpegli.adaptiveQuantization = adaptive
                    }
                } } } }
                check("smoothing", .jpegli, 6) { $0.jpegli.smoothing = 100 }
            }
            for level in 0...9 { check("level \(level)", .libpng, 0.01) { $0.libpng.level = level } }
            for filter in PNGFilter.allCases { for interlaced in [false, true] {
                check("\(filter) \(interlaced)", .libpng, 0.01) { $0.libpng.filter = filter; $0.libpng.interlaced = interlaced }
            } }
            for chroma in ChromaSubsampling.allCases { for depth in AVIFDepth.allCases {
                check("\(chroma) \(depth)", .libavif, 3) { $0.libavif.chroma = chroma; $0.libavif.depth = depth }
            } }
            for speed in [0, 3, 10] { check("speed \(speed)", .libavif, 3) { $0.libavif.speed = speed } }
            for depth in AVIFDepth.allCases { check("lossless \(depth)", .libavif, 0.01) { $0.libavif.lossless = true; $0.libavif.depth = depth } }
            for chroma in ChromaSubsampling.allCases { for depth in HEICDepth.allCases {
                check("\(chroma) \(depth)", .libheif, 3) { $0.libheif.chroma = chroma; $0.libheif.depth = depth }
            } }
            for preset in X265Preset.allCases { check("\(preset)", .libheif, 3) { $0.libheif.preset = preset } }
            for tune in X265Tune.allCases { check("\(tune)", .libheif, 3) { $0.libheif.tune = tune } }
            for depth in HEICDepth.allCases { check("lossless \(depth)", .libheif, 0.01) { $0.libheif.lossless = true; $0.libheif.depth = depth } }
        }
    }

    func testLosslessGivesBackEveryPixel() throws {
        for bits in [8, 16] { for alpha in [false, true] {
            let original = noise(97, 61, bits: bits, alpha: alpha)
            let before = samples(original, bits: bits)
            for format in [OutputFormat.libpng, .libavif, .libheif] {
                let after = try write(original, format) { $0.libavif.lossless = true; $0.libheif.lossless = true }
                XCTAssertEqual(after.bitsPerComponent > 8, bits > 8, "\(format) \(bits)")
                let worst = zip(before, samples(after, bits: bits)).reduce(0) { max($0, abs(Int($1.0) - Int($1.1))) }
                // 16 bits: a file of 10 or 12 bits gives the value back within its own rounding.
                XCTAssertLessThanOrEqual(worst, bits == 8 ? 0 : (format == .libpng ? 0 : 64), "\(format) \(bits) alpha \(alpha)")
            }
        } }
    }

    func testDeepOriginalsOfTheseFormatsAreRead() async throws {
        let dir = Fixture.tempDir()
        let step = ActionStep(.mirror)
        for (format, name) in [(OutputFormat.libheif, "ten.heic"), (.libavif, "twelve.avif")] {
            var settings = FormatSettings()
            settings.libheif.depth = .ten; settings.libavif.depth = .twelve
            let input = EncoderInput(frames: [Fixture.image()], delays: [], loopCount: 0, metadata: CGImageMetadataCreateMutable(), orientation: 1)
            let url = dir.appendingPathComponent(name)
            try LibraryEncoder.encode(input, format: format, settings: settings, threads: 4).write(to: url)
            for output in OutputFormat.writableFormats { for steps in [[], [step]] {
                let s = await convert([url], recipe(steps, format: output, folder: dir.appendingPathComponent("\(name)-\(output)-\(steps.count)")))
                guard let out = s.results.first?.outputs.first else { XCTFail("\(name) to \(output): \(status(s))"); continue }
                if steps.isEmpty { XCTAssertLessThan(difference(Fixture.pixels(url), Fixture.pixels(out)), output == .gif ? 12 : 3, "\(name) to \(output)") }
            } }
        }
    }

    func testQualityChangesTheWeight() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 640, height: 480)
        for format in [OutputFormat.jpegli, .libavif, .libheif] {
            var sizes: [Int64] = []
            for quality in [0, 30, 80, 100] {
                var r = recipe(format: format, folder: dir.appendingPathComponent("\(format)-\(quality)"))
                r.output.formats.jpegli.quality = quality
                r.output.formats.libavif.quality = quality
                r.output.formats.libheif.quality = quality
                let s = await convert([input], r)
                XCTAssertEqual(s.converted, 1, "\(format) \(quality): \(status(s))")
                sizes.append(s.outputBytes)
            }
            XCTAssertEqual(sizes, sizes.sorted(), "\(format)")
            XCTAssertLessThan(sizes[0], sizes[3], "\(format)")
        }
    }

    // MARK: Colors

    func testProfiles() async {
        let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
        let dir = Fixture.tempDir()
        let ctx = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: p3, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(colorSpace: p3, components: [0.9, 0.3, 0.2, 1])!)
        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        let input = Fixture.write([ctx.makeImage()!], to: dir.appendingPathComponent("p3.png"), type: "public.png")
        let plain = Fixture.png(in: dir)
        for format in Self.formats {
            let s = await convert([input], recipe(format: format, folder: dir.appendingPathComponent("\(format)")))
            guard let out = s.results.first?.outputs.first else { XCTFail("\(format): \(status(s))"); continue }
            XCTAssertTrue((Fixture.properties(out)["ProfileName"] as? String ?? "").contains("P3"), "\(format)")
            XCTAssertLessThan(difference(Fixture.pixels(input), Fixture.pixels(out)), 2, "\(format)")
            // The picture is sRGB for who reads it, with a profile or without.
            let t = await convert([plain], recipe(format: format, folder: dir.appendingPathComponent("\(format)-srgb")))
            guard let srgb = t.results.first?.outputs.first, let img = image(srgb) else { XCTFail("\(format): \(status(t))"); continue }
            XCTAssertTrue((Fixture.properties(srgb)["ProfileName"] as? String ?? "sRGB").contains("sRGB"), "\(format) \(String(describing: img.colorSpace))")
            XCTAssertLessThan(difference(Fixture.pixels(plain), Fixture.pixels(srgb)), 3, "\(format)")
        }
    }

    // MARK: Shape

    func testSmallNarrowAndOddImages() throws {
        for (w, h) in [(1, 1), (2, 1), (1, 7), (3, 3), (15, 17), (500, 2), (2, 500), (63, 65)] {
            let original = noise(w, h, bits: 8, alpha: false)
            for format in Self.formats {
                for chroma in ChromaSubsampling.allCases {
                    do {
                        let img = try write(original, format) { $0.jpegli.chroma = chroma; $0.libavif.chroma = chroma; $0.libheif.chroma = chroma }
                        XCTAssertEqual([img.width, img.height], [w, h], "\(format) \(chroma)")
                    } catch { XCTFail("\(format) \(chroma) \(w) x \(h): \(error)") }
                }
                if format == .libavif || format == .libheif {
                    let img = try write(original, format) { $0.libavif.lossless = true; $0.libheif.lossless = true }
                    XCTAssertEqual(difference(Fixture.pixels(original), Fixture.pixels(img)), 0, "\(format) \(w) x \(h)")
                }
            }
        }
    }

    func testEveryOrientation() async {
        for format in Self.formats {
            for orientation in 1...8 {
                let dir = Fixture.tempDir()
                defer { try? FileManager.default.removeItem(at: dir) }
                let input = Fixture.jpegWithMetadata(in: dir, orientation: orientation)
                for straighten in [true, false] {
                    var r = recipe(format: format, folder: dir.appendingPathComponent("\(straighten)"))
                    r.output.autoOrient = straighten
                    let s = await convert([input], r)
                    guard let out = s.results.first?.outputs.first else { XCTFail("\(format): \(status(s))"); continue }
                    func shown(_ url: URL) -> Fixture.Pixels {
                        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                       kCGImageSourceThumbnailMaxPixelSize: 400] as [CFString: Any]
                        let src = CGImageSourceCreateWithURL(url as CFURL, nil)!
                        return Fixture.pixels(CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)!)
                    }
                    XCTAssertLessThan(difference(shown(input), shown(out)), 4, "\(format) orientation \(orientation) straightened \(straighten)")
                }
            }
        }
    }

    func testResolution() async {
        for format in Self.formats {
            let dir = Fixture.tempDir()
            let input = Fixture.write([Fixture.image()], to: dir.appendingPathComponent("print.jpg"), type: "public.jpeg",
                                      properties: [kCGImagePropertyDPIWidth: 300, kCGImagePropertyDPIHeight: 300])
            let s = await convert([input], recipe(format: format, folder: dir.appendingPathComponent("out")))
            guard let out = s.results.first?.outputs.first else { XCTFail("\(format): \(status(s))"); continue }
            XCTAssertEqual(Fixture.properties(out)["DPIWidth"] as? Double ?? 0, 300, accuracy: 0.5, "\(format)")
        }
    }

    // MARK: x265

    /// libheif has values of its own for what the priority and the slow presets choose: every choice has to change the file.
    func testPresetsAndTunesOfHEICAreUsed() throws {
        let original = Fixture.image(width: 640, height: 480)
        func weight(_ preset: X265Preset, _ tune: X265Tune) throws -> Int {
            var settings = FormatSettings()
            settings.libheif.quality = 80; settings.libheif.preset = preset; settings.libheif.tune = tune
            let input = EncoderInput(frames: [original], delays: [], loopCount: 0, metadata: CGImageMetadataCreateMutable(), orientation: 1)
            return try LibraryEncoder.encode(input, format: .libheif, settings: settings, threads: 4).count
        }
        // Without the options of the tune the grain weighs twice the PSNR, and the slowest preset as much as the others.
        let ssim = try weight(.slow, .ssim), psnr = try weight(.slow, .psnr), grain = try weight(.slow, .grain)
        XCTAssertLessThan(psnr, ssim)
        XCTAssertLessThan(Double(grain), Double(psnr) * 1.5)
        XCTAssertGreaterThan(Double(try weight(.placebo, .ssim)), Double(try weight(.slower, .ssim)) * 1.2)
    }

    func testEveryPresetOfHEICOnSmallImages() throws {
        for (w, h) in [(1, 1), (16, 16), (500, 20), (31, 31), (33, 32), (40, 300)] {
            let original = noise(w, h, bits: 8, alpha: false)
            for preset in X265Preset.allCases { for depth in [HEICDepth.eight, .ten] {
                do {
                    let img = try write(original, .libheif) { $0.libheif.preset = preset; $0.libheif.depth = depth }
                    XCTAssertEqual([img.width, img.height], [w, h], "\(preset) \(depth)")
                } catch { XCTFail("\(preset) \(depth) \(w) x \(h): \(error)") }
            } }
        }
    }

    func testMostPixelsOfHEIC() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 60, height: 60)
        let step = ActionStep(.resize, params: ["mode": .text("width"), "width": .number(12_000)])
        let s = await convert([input], recipe([step], format: .libheif, folder: dir.appendingPathComponent("out")))
        guard case .failed(let text)? = s.results.first?.status else { return XCTFail(status(s)) }
        XCTAssertEqual(text, NamiConvertError.tooManyPixels("HEIC (libheif)", 142).localizedDescription)
    }

    func testManyFilesAtTheSameTime() {
        let originals = (0..<16).map { noise(200 + $0 * 7, 150, bits: 8, alpha: false) }
        let failures = NSMutableArray(), lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: originals.count * Self.formats.count) { i in
            let format = Self.formats[i % Self.formats.count], original = originals[i / Self.formats.count]
            do {
                let img = try write(original, format) { $0.libheif.lossless = true; $0.libavif.lossless = true; $0.libheif.preset = .fast }
                if format != .jpegli, difference(Fixture.pixels(original), Fixture.pixels(img)) != 0 { throw NamiConvertError.renderFailed }
            } catch { lock.lock(); failures.add("\(format): \(error)"); lock.unlock() }
        }
        XCTAssertEqual(failures.count, 0, "\(failures)")
    }

    // MARK: Metadata

    /// libpng refuses these profiles, which other programs write and macOS reads.
    func testProfilesWithAnOddLength() throws {
        let icc = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3)?.copyICCData() as Data?)
        for extra in [1, 2, 3, 4] {
            for rightLength in [true, false] {
                var data = icc + Data(count: extra)
                if rightLength { withUnsafeBytes(of: UInt32(data.count).bigEndian) { data.replaceSubrange(0..<4, with: $0) } }
                guard let space = CGColorSpace(iccData: data as CFData) else { continue }
                let ctx = CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
                ctx.setFillColor(CGColor(colorSpace: space, components: [0.9, 0.2, 0.1, 1])!)
                ctx.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
                let original = ctx.makeImage()!
                let after = try write(original, .libpng)
                XCTAssertLessThan(difference(Fixture.pixels(original), Fixture.pixels(after)), 1, "\(extra) \(rightLength)")
            }
        }
    }

    func testEXIFSaysWhenTheColorsAreNotSRGB() async {
        let dir = Fixture.tempDir()
        let p3 = Fixture.image().copy(colorSpace: CGColorSpace(name: CGColorSpace.displayP3)!)!
        for (image, name, value) in [(Fixture.image(), "srgb", 1), (p3, "p3", 65_535)] {
            let input = Fixture.write([image], to: dir.appendingPathComponent("\(name).jpg"), type: "public.jpeg",
                                      properties: [kCGImagePropertyExifDictionary: [kCGImagePropertyExifISOSpeedRatings: [200]]])
            for format in Self.formats + [.webp, .jpegXL] {
                let s = await convert([input], recipe(format: format, folder: dir.appendingPathComponent("\(name)-\(format)")))
                guard let out = s.results.first?.outputs.first else { XCTFail("\(format): \(status(s))"); continue }
                let exif = Fixture.properties(out)["{Exif}"] as? [String: Any]
                if let written = exif?["ColorSpace"] as? Int { XCTAssertEqual(written, value, "\(format) \(name)") }
            }
        }
    }

    /// The bits chosen for the other files must not take anything away here.
    func testLosslessKeepsTheBitsOfTheOriginal() throws {
        let original = noise(40, 40, bits: 16, alpha: false)
        for format in [OutputFormat.libavif, .libheif] {
            let img = try write(original, format) {
                $0.libavif.lossless = true; $0.libavif.depth = .eight; $0.libheif.lossless = true; $0.libheif.depth = .eight
            }
            XCTAssertGreaterThan(img.bitsPerComponent, 8, "\(format)")
        }
    }

    // MARK: Settings

    func testSettingsOutOfRangeAreBroughtBack() throws {
        let original = Fixture.image()
        for value in [-1000, 1000] {
            for format in Self.formats {
                _ = try write(original, format) {
                    $0.jpegli.quality = value; $0.jpegli.smoothing = value; $0.libpng.level = value
                    $0.libavif.quality = value; $0.libavif.speed = value; $0.libheif.quality = value
                }
            }
        }
    }

    func testSettingsSurviveSavingAndOldPresetsOpen() throws {
        var s = FormatSettings()
        s.jpegli.chroma = .quarter; s.jpegli.smoothing = 12; s.libpng.filter = .paeth; s.libpng.level = 9
        s.libavif.lossless = true; s.libavif.depth = .twelve; s.libheif.preset = .veryslow; s.libheif.tune = .grain; s.libheif.depth = .ten
        s.webp.choose(.photo); s.webp.targetSize = 300; s.webp.sharpYUV = true; s.tiff.compression = .zip
        XCTAssertEqual(try JSONDecoder().decode(FormatSettings.self, from: JSONEncoder().encode(s)), s)
        // A preset without the new formats takes their usual values.
        let old = try JSONDecoder().decode(FormatSettings.self, from: Data(#"{"jpeg":{"quality":70},"webp":{"quality":50,"lossless":false}}"#.utf8))
        XCTAssertEqual(old.jpeg.quality, 70)
        XCTAssertEqual(old.webp.quality, 50)
        XCTAssertEqual(old.webp.filterStrength, 60)
        XCTAssertEqual(old.jpegli, JpegliSettings())
        XCTAssertEqual(old.libheif, LibheifSettings())
    }

    func testSameAsTheOriginalUsesApple() {
        for (type, format) in [("public.jpeg", OutputFormat.jpeg), ("public.png", .png), ("public.heic", .heic)] {
            XCTAssertEqual(OutputFormat.resolved(.sameAsSource, sourceType: type), format)
        }
        XCTAssertEqual(OutputFormat.resolved(.sameAsSource, sourceType: "public.avif"), OutputFormat.avif.isWritable ? .avif : .libavif)
        for format in Self.formats {
            XCTAssertTrue(format.isWritable)
            XCTAssertEqual(format.fileExtension, format.appleTwin.fileExtension)
            XCTAssertEqual(format.typeIdentifier, format.appleTwin.typeIdentifier)
        }
    }

    // MARK: WebP and TIFF

    func testWebPOptions() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 640, height: 480)
        func bytes(_ label: String, _ change: (inout WebPSettings) -> Void) async -> Int64 {
            var r = recipe(format: .webp, folder: dir.appendingPathComponent(label))
            r.output.formats.webp.lossless = false
            change(&r.output.formats.webp)
            let s = await convert([input], r)
            guard let out = s.results.first?.outputs.first else { XCTFail("\(label): \(status(s))"); return 0 }
            XCTAssertLessThan(difference(Fixture.pixels(input), Fixture.pixels(out)), 12, label)
            return s.outputBytes
        }
        for kind in WebPPresetKind.allCases { _ = await bytes("\(kind)") { $0.choose(kind) } }
        _ = await bytes("sharp") { $0.sharpYUV = true }
        _ = await bytes("filter") { $0.filterStrength = 100; $0.filterSharpness = 7 }
        let small = await bytes("5 kB") { $0.targetSize = 5; $0.quality = 100 }
        XCTAssertEqual(Double(small), 5000, accuracy: 1000)
    }

    func testTIFFCompressions() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 640, height: 480)
        for compression in TIFFCompression.allCases {
            var r = recipe(format: .tiff, folder: dir.appendingPathComponent(compression.rawValue))
            r.output.formats.tiff.compression = compression
            let s = await convert([input], r)
            guard let out = s.results.first?.outputs.first else { XCTFail("\(compression): \(status(s))"); continue }
            XCTAssertEqual((Fixture.properties(out)["{TIFF}"] as? [String: Any])?["Compression"] as? Int, compression.tagValue)
            XCTAssertEqual(difference(Fixture.pixels(input), Fixture.pixels(out)), 0, "\(compression)")
        }
    }
}
