import XCTest
import CoreImage
import ImageIO
import UniformTypeIdentifiers
@testable import NamiConvertCore

/// What each format keeps of an image: colors, depth, transparency, orientation, pages.
final class ColorAndFormatTests: XCTestCase {
    private let p3 = CGColorSpace(name: CGColorSpace.displayP3)!

    private func solid(_ w: Int, _ h: Int, _ space: CGColorSpace, _ color: [CGFloat], bits: Int = 8) -> CGImage {
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: bits, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(colorSpace: space, components: color)!)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()!
    }

    /// First pixel of a file, as 8-bit values in the color space the file declares.
    private func ownValues(_ url: URL) -> [Int] {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil),
              let space = img.colorSpace, space.model == .rgb else { return [] }
        var d = [UInt8](repeating: 0, count: img.width * img.height * 4)
        d.withUnsafeMutableBytes { b in
            let c = CGContext(data: b.baseAddress, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4,
                              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            c?.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
        }
        return (0..<4).map { Int(d[$0]) }
    }

    private func image(_ url: URL, frame: Int = 0) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, frame, nil) }
    }

    private func hasAlpha(_ img: CGImage) -> Bool {
        switch img.alphaInfo {
        case .none, .noneSkipLast, .noneSkipFirst: return false
        default: return true
        }
    }

    /// Gray image, mid gray in the central square; outside it transparent, or white when `alpha` is false.
    private func gray(_ w: Int, _ h: Int, deep: Bool, alpha: Bool) -> CGImage {
        let cs = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!
        let ch = alpha ? 2 : 1, sample = deep ? 2 : 1
        var data = [UInt8](repeating: 0, count: w * h * ch * sample)
        for y in 0..<h { for x in 0..<w {
            let inside = x >= w / 4 && x < 3 * w / 4 && y >= h / 4 && y < 3 * h / 4
            let o = (y * w + x) * ch * sample
            let g: UInt16 = inside ? 0x8080 : (alpha ? 0 : 0xFFFF), a: UInt16 = inside ? 0xFFFF : 0
            if deep {
                data[o] = UInt8(g & 0xFF); data[o + 1] = UInt8(g >> 8)
                if alpha { data[o + 2] = UInt8(a & 0xFF); data[o + 3] = UInt8(a >> 8) }
            } else {
                data[o] = UInt8(g >> 8)
                if alpha { data[o + 1] = UInt8(a >> 8) }
            }
        } }
        var info = (alpha ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.none).rawValue
        if deep { info |= CGBitmapInfo.byteOrder16Little.rawValue }
        return CGImage(width: w, height: h, bitsPerComponent: 8 * sample, bitsPerPixel: 8 * sample * ch, bytesPerRow: w * ch * sample,
                       space: cs, bitmapInfo: CGBitmapInfo(rawValue: info), provider: CGDataProvider(data: Data(data) as CFData)!,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    private func status(_ s: BatchSummary) -> String { "\(String(describing: s.results.first?.status))" }

    // MARK: Colors

    func testDisplayP3ColorsAreKept() async {
        // Actions that leave a plain color as it is: the red of Display P3 has no place in sRGB, so a
        // step through sRGB would show.
        let steps: [ActionStep] = [
            ActionStep(.brightnessContrast), ActionStep(.gamma, params: ["gamma": .number(1.0001)]), ActionStep(.levels),
            ActionStep(.exposure), ActionStep(.hueSaturationLightness), ActionStep(.colorBalance), ActionStep(.temperatureTint),
            ActionStep(.vibrance, params: ["amount": .number(0)]), ActionStep(.sepia, params: ["intensity": .number(0)]),
            ActionStep(.unsharpMask), ActionStep(.unsharpMask, params: ["threshold": .number(5)]), ActionStep(.sharpen),
            ActionStep(.gaussianBlur), ActionStep(.median), ActionStep(.noiseReduction, params: ["level": .number(0)]),
            ActionStep(.addNoise, params: ["amount": .number(0)]), ActionStep(.shadowsHighlights, params: ["shadows": .number(0)]),
            ActionStep(.clearTransparent), ActionStep(.colorToTransparent), ActionStep(.reduceColors),
            ActionStep(.resize, params: ["width": .number(32), "height": .number(32)]), ActionStep(.mirror), ActionStep(.text),
            ActionStep(.autoLevels), ActionStep(.normalize)
        ]
        for step in steps {
            let dir = Fixture.tempDir()
            let input = Fixture.write([solid(64, 64, p3, [1, 0, 0, 1])], to: dir.appendingPathComponent("p3.png"), type: "public.png")
            let s = await convert([input], recipe([step], folder: dir.appendingPathComponent("out")))
            guard let out = s.results.first?.outputs.first else { XCTFail("\(step.kind): \(status(s))"); continue }
            let v = ownValues(out)
            XCTAssertTrue((Fixture.properties(out)["ProfileName"] as? String ?? "").contains("P3"), "\(step.kind): profile")
            // A palette rounds the color a little; a step through sRGB would give about (234, 51, 35).
            let slack = step.kind == .reduceColors ? 8 : 3
            XCTAssertTrue(v.count == 4 && v[0] >= 255 - slack && v[1] <= slack && v[2] <= slack, "\(step.kind): \(v)")
        }
    }

    func testGIFIsWrittenInSRGB() async {
        let dir = Fixture.tempDir()
        let input = Fixture.write([solid(64, 64, p3, [1, 0, 0, 1])], to: dir.appendingPathComponent("p3.png"), type: "public.png")
        let s = await convert([input], recipe(format: .gif, folder: dir.appendingPathComponent("out")))
        guard let out = s.results.first?.outputs.first else { return XCTFail(status(s)) }
        // A GIF has no profile: its colors are those of sRGB, the nearest the format can show.
        XCTAssertFalse((Fixture.properties(out)["ProfileName"] as? String ?? "").contains("P3"))
        XCTAssertEqual(Fixture.pixels(out).at(5, 5), [255, 0, 0, 255])
    }

    func testSixteenBitsAreKeptWhereTheFormatHasThem() async {
        for format in OutputFormat.writableFormats {
            let dir = Fixture.tempDir()
            let input = Fixture.write([solid(64, 64, p3, [1, 0.2, 0.1, 1], bits: 16)], to: dir.appendingPathComponent("deep.png"), type: "public.png")
            let s = await convert([input], recipe([ActionStep(.mirror)], format: format, folder: dir.appendingPathComponent("out")))
            guard let out = s.results.first?.outputs.first, let img = image(out) else { XCTFail("\(format): \(status(s))"); continue }
            // AVIF and HEIC hold 10 bits, or 12: ImageIO says how many it finds.
            let bits: [OutputFormat: Int] = [.png: 16, .tiff: 16, .jpegXL: 16, .libpng: 16, .libavif: 10, .libheif: 10]
            XCTAssertEqual(img.bitsPerComponent, bits[format] ?? 8, "\(format)")
            XCTAssertFalse(hasAlpha(img), "\(format): an opaque image got an alpha channel")
        }
    }

    func testRenderingIntentGivesAPicture() async {
        for intent in ["perceptual", "relativeColorimetric", "saturation", "absoluteColorimetric"] {
            let dir = Fixture.tempDir()
            let input = Fixture.write([solid(64, 64, p3, [1, 0, 0, 1])], to: dir.appendingPathComponent("p3.png"), type: "public.png")
            let step = ActionStep(.convertProfile, params: ["profile": .text("sRGB"), "intent": .text(intent)])
            for format in [OutputFormat.png, .jpeg] {
                let s = await convert([input], recipe([step], format: format, folder: dir.appendingPathComponent("out-\(format.rawValue)")))
                guard let out = s.results.first?.outputs.first else { XCTFail("\(intent) \(format): \(status(s))"); continue }
                let v = Fixture.pixels(out).at(10, 10)
                XCTAssertTrue(v[0] >= 250 && v[1] <= 12 && v[2] <= 12 && v[3] == 255, "\(intent) \(format): \(v)")
                XCTAssertTrue((Fixture.properties(out)["ProfileName"] as? String ?? "").contains("sRGB"), "\(intent) \(format)")
            }
        }
    }

    func testBufferAndImageRenderingAgree() throws {
        let kit = ImageToolkit(context: CIContext(options: [.cacheIntermediates: false, .workingFormat: CIFormat.RGBAh]), limits: ImageLimits())
        let picture = CIImage(cgImage: Fixture.image(width: 37, height: 23, border: 5, alpha: true))
        let rect = picture.extent
        for (channels, deep) in [(4, false), (4, true), (2, false), (2, true), (1, false), (1, true)] {
            let space = channels == 4 ? ColorSpaces.sRGB : ColorSpaces.gray
            let direct = try RawFrame(width: 37, height: 23, channels: channels, deep: deep)
            let through = try RawFrame(width: 37, height: 23, channels: channels, deep: deep)
            XCTAssertTrue(kit.rendersDirectly(direct.ciFormat), "channels \(channels) deep \(deep)")
            try kit.render(picture, from: rect, into: direct, space: space)
            _ = try kit.renderThroughImage(picture, from: rect, into: through, space: space)
            let a = UnsafeRawBufferPointer(start: direct.bytes, count: direct.byteCount)
            let b = UnsafeRawBufferPointer(start: through.bytes, count: through.byteCount)
            var worst = 0
            let sample = deep ? 2 : 1
            for i in stride(from: 0, to: a.count, by: sample) {
                // 16-bit values are compared by their high byte.
                worst = max(worst, abs(Int(a[i + sample - 1]) - Int(b[i + sample - 1])))
            }
            XCTAssertLessThanOrEqual(worst, 1, "channels \(channels) deep \(deep)")
            XCTAssertFalse(a.allSatisfy { $0 == 0 }, "nothing was drawn")
        }
    }

    // MARK: Transparency

    func testOpaqueImagesHaveNoAlphaChannel() async {
        let shrink = ActionStep(.resize, params: ["width": .number(80), "height": .number(80)])
        for format in OutputFormat.writableFormats {
            let dir = Fixture.tempDir()
            let opaque = await convert([Fixture.png(in: dir)], recipe([shrink], format: format, folder: dir.appendingPathComponent("a")))
            guard let a = opaque.results.first?.outputs.first, let img = image(a) else { XCTFail("\(format): \(status(opaque))"); continue }
            XCTAssertFalse(hasAlpha(img), "\(format): an opaque image got an alpha channel")
            let clear = await convert([Fixture.png(in: dir, name: "clear", border: 10, alpha: true)],
                                      recipe([shrink], format: format, folder: dir.appendingPathComponent("b")))
            guard let b = clear.results.first?.outputs.first, let img2 = image(b) else { XCTFail("\(format): \(status(clear))"); continue }
            XCTAssertEqual(hasAlpha(img2), format.supportsAlpha, "\(format)")
            let corner = Fixture.pixels(b).at(1, 1)
            if format.supportsAlpha { XCTAssertEqual(corner[3], 0, "\(format)") } else {
                // jpegli spares on the blue next to a strong edge, which the eye does not see.
                XCTAssertTrue(corner.allSatisfy { $0 >= (format == .jpegli ? 235 : 250) }, "\(format): \(corner)")
            }
        }
    }

    func testGrayImagesInEveryFormat() async {
        for (deep, alpha) in [(false, true), (true, true), (false, false), (true, false)] {
            for format in OutputFormat.writableFormats {
                let dir = Fixture.tempDir()
                let input = Fixture.write([gray(64, 64, deep: deep, alpha: alpha)], to: dir.appendingPathComponent("gray.png"), type: "public.png")
                let s = await convert([input], recipe([ActionStep(.mirror)], format: format, folder: dir.appendingPathComponent("out")))
                let label = "\(format) deep \(deep) alpha \(alpha)"
                guard let out = s.results.first?.outputs.first, let img = image(out) else { XCTFail("\(label): \(status(s))"); continue }
                let px = Fixture.pixels(out)
                let center = px.at(32, 32), corner = px.at(1, 1)
                // The picture is there, with its gray.
                XCTAssertTrue(center[3] == 255 && center[..<3].allSatisfy { abs($0 - 128) <= 6 }, "\(label): center \(center)")
                if alpha && format.supportsAlpha {
                    XCTAssertEqual(corner[3], 0, "\(label): corner \(corner)")
                } else {
                    XCTAssertTrue(corner.allSatisfy { $0 >= 250 }, "\(label): corner \(corner)")
                }
                XCTAssertEqual(img.colorSpace?.model == .monochrome, format.writesGray && format != .gif, label)
            }
        }
    }

    // MARK: Formats

    func testHEIC() async throws {
        try XCTSkipUnless(OutputFormat.heic.isWritable, "This macOS does not write HEIC")
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 400, height: 300, border: 20, alpha: true)
        var r = recipe(format: .heic, folder: dir.appendingPathComponent("out"))
        let s = await convert([input], r)
        guard let out = s.results.first?.outputs.first else { return XCTFail(status(s)) }
        XCTAssertEqual(out.pathExtension, "heic")
        let px = Fixture.pixels(out)
        XCTAssertEqual([px.width, px.height], [400, 300])
        XCTAssertEqual(px.at(2, 2)[3], 0, "transparency is kept")
        XCTAssertEqual(px.at(200, 150)[3], 255)
        // The quality changes the size of the file.
        r.output.formats.heic.quality = 20
        r.output.folderPath = dir.appendingPathComponent("low").path
        let low = await convert([input], r)
        XCTAssertLessThan(low.outputBytes, s.outputBytes)
        // 'Same as the original' writes a HEIC again, with the extension the file had.
        for name in ["one.heic", "two.HEIF"] {
            let source = dir.appendingPathComponent(name)
            try FileManager.default.copyItem(at: out, to: source)
            let same = await convert([source], recipe(format: .sameAsSource, folder: dir.appendingPathComponent("same")))
            guard let again = same.results.first?.outputs.first else { XCTFail("\(name): \(status(same))"); continue }
            XCTAssertEqual(again.lastPathComponent, name)
            // ImageIO names the type after the extension: both are the same kind of file.
            let type = CGImageSourceCreateWithURL(again as CFURL, nil).flatMap { CGImageSourceGetType($0) as String? } ?? ""
            XCTAssertTrue(["public.heic", "public.heif"].contains(type), "\(name): \(type)")
            XCTAssertEqual(Fixture.pixels(again).at(2, 2)[3], 0, name)
        }
    }

    func testAVIFAtTheTopOfTheScale() async throws {
        try XCTSkipUnless(OutputFormat.avif.isWritable, "This macOS does not write AVIF")
        let dir = Fixture.tempDir()
        var r = recipe(format: .avif, folder: dir.appendingPathComponent("out"))
        r.output.formats.avif.quality = 100
        let s = await convert([Fixture.png(in: dir, width: 400, height: 300)], r)
        XCTAssertEqual(s.converted, 1, status(s))
        XCTAssertGreaterThan(s.outputBytes, 0)
    }

    func testSameAsSourceKeepsTheExtension() async {
        let dir = Fixture.tempDir()
        let out = dir.appendingPathComponent("out")
        for (name, type) in [("photo.jpeg", "public.jpeg"), ("IMG.JPG", "public.jpeg"), ("scan.tiff", "public.tiff"), ("pic.PNG", "public.png")] {
            let input = Fixture.write([Fixture.image()], to: dir.appendingPathComponent(name), type: type)
            let same = await convert([input], recipe(format: .sameAsSource, folder: out))
            XCTAssertEqual(same.results.first?.outputs.first?.lastPathComponent, name)
        }
        // A format chosen by name has its usual extension.
        let chosen = await convert([dir.appendingPathComponent("photo.jpeg")], recipe(format: .jpeg, folder: dir.appendingPathComponent("chosen")))
        XCTAssertEqual(chosen.results.first?.outputs.first?.lastPathComponent, "photo.jpg")
        XCTAssertEqual(OutputFormat.jpeg.fileExtension(keeping: "JPE"), "JPE")
        XCTAssertEqual(OutputFormat.jpeg.fileExtension(keeping: "png"), "jpg")
        XCTAssertEqual(OutputFormat.heic.fileExtension(keeping: "heif"), "heif")
        XCTAssertEqual(OutputFormat.tiff.fileExtension(keeping: ""), "tif")
    }

    func testIcons() async throws {
        let dir = Fixture.tempDir()
        let sizes = [16, 32, 128, 256, 512]
        let icns = dir.appendingPathComponent("app.icns")
        let d = try XCTUnwrap(CGImageDestinationCreateWithURL(icns as CFURL, "com.apple.icns" as CFString, sizes.count, nil))
        for s in sizes { CGImageDestinationAddImage(d, Fixture.image(width: s, height: s), nil) }
        XCTAssertTrue(CGImageDestinationFinalize(d))
        XCTAssertGreaterThan(Fixture.frameCount(icns), 1)
        XCTAssertTrue(isConvertibleImage(icns))
        // An icon file holds one picture in several sizes: the largest is converted, not a sequence.
        for format in [OutputFormat.webp, .tiff, .gif, .png] {
            let s = await convert([icns], recipe(format: format, folder: dir.appendingPathComponent("out-\(format.rawValue)")))
            guard let out = s.results.first?.outputs.first else { XCTFail("\(format): \(status(s))"); continue }
            XCTAssertEqual(Fixture.frameCount(out), 1, "\(format)")
            XCTAssertEqual(Fixture.pixels(out).width, 512, "\(format)")
        }
        // Windows icons and cursors are not converted.
        for ext in ["ico", "cur", "ICO"] {
            XCTAssertFalse(isConvertibleImage(dir.appendingPathComponent("win.\(ext)")), ext)
        }
        if let ico = CGImageDestinationCreateWithURL(dir.appendingPathComponent("real.ico") as CFURL, "com.microsoft.ico" as CFString, 1, nil) {
            CGImageDestinationAddImage(ico, Fixture.image(width: 32, height: 32), nil)
            if CGImageDestinationFinalize(ico) {
                let s = await convert([dir.appendingPathComponent("real.ico")], recipe(folder: dir.appendingPathComponent("ico")))
                XCTAssertEqual(s.results.first?.status, .failed(NamiConvertError.inputNotSupported("ICO").localizedDescription))
            }
        }
    }

    func testWhatCountsAsAConvertibleImage() {
        for name in ["a.jpg", "a.JPEG", "a.png", "a.tif", "a.heic", "a.webp", "a.gif", "a.icns", "a.dng", "a.psd", "a.svg", "a.SVG", "a.svgz", "a.ai", "a.AI"] {
            XCTAssertTrue(isConvertibleImage(URL(fileURLWithPath: "/tmp/\(name)")), name)
        }
        for name in ["a.ico", "a.cur", "a.txt", "a.mp4", "a.pdf", "a", "a.zip"] {
            XCTAssertFalse(isConvertibleImage(URL(fileURLWithPath: "/tmp/\(name)")), name)
        }
        // The panel that adds the files lets them be chosen.
        let panel = convertibleContentTypes()
        for ext in ["jpg", "svg", "svgz", "ai"] {
            let type = UTType(filenameExtension: ext)
            XCTAssertTrue(panel.contains { type?.conforms(to: $0) == true }, ext)
            XCTAssertTrue(readableTypeIdentifiers().contains(type?.identifier ?? "-"), ext)
        }
        XCTAssertFalse(readableTypeIdentifiers().contains("com.microsoft.ico"))
    }

    // MARK: Orientation

    func testOrientationWithoutStraightening() async {
        for format in OutputFormat.writableFormats {
            let dir = Fixture.tempDir()
            // Stored 160 × 120, to be shown turned: 120 × 160.
            let input = Fixture.jpegWithMetadata(in: dir, orientation: 6)
            var r = recipe(format: format, folder: dir.appendingPathComponent("out"))
            r.output.autoOrient = false
            let s = await convert([input], r)
            guard let out = s.results.first?.outputs.first, let img = image(out) else { XCTFail("\(format): \(status(s))"); continue }
            let orientation = (Fixture.properties(out)["Orientation"] as? Int) ?? 1
            let shown = orientation >= 5 ? [img.height, img.width] : [img.width, img.height]
            XCTAssertEqual(shown, [120, 160], "\(format): the picture is shown turned the wrong way")
            // Where the format stores the orientation the pixels stay as they were.
            XCTAssertEqual(orientation, format.keepsOrientation ? 6 : 1, "\(format)")
        }
    }

    func testPagesAndFramesAreStraightened() async {
        let dir = Fixture.tempDir()
        let tif = Fixture.write([Fixture.image(), Fixture.image(border: 30)], to: dir.appendingPathComponent("pages.tif"), type: "public.tiff",
                                properties: [kCGImagePropertyOrientation: 6], frameProperties: [kCGImagePropertyOrientation: 6])
        var r = recipe(format: .tiff, folder: dir.appendingPathComponent("out"))
        r.output.autoOrient = false
        let s = await convert([tif], r)
        guard let out = s.results.first?.outputs.first else { return XCTFail(status(s)) }
        XCTAssertEqual(Fixture.frameCount(out), 2)
        for frame in 0..<2 {
            let img = image(out, frame: frame)
            XCTAssertEqual([img?.width ?? 0, img?.height ?? 0], [120, 160], "page \(frame)")
        }
    }

    func testLosslessRotationOfATurnedPNG() async {
        let dir = Fixture.tempDir()
        let input = Fixture.write([Fixture.image()], to: dir.appendingPathComponent("turned.png"), type: "public.png",
                                  properties: [kCGImagePropertyOrientation: 6])
        // Shown 120 × 160; a quarter turn more shows it 160 × 120 again.
        let s = await convert([input], recipe([ActionStep(.losslessRotate)], format: .png, folder: dir.appendingPathComponent("out")))
        guard let out = s.results.first?.outputs.first, let img = image(out) else { return XCTFail(status(s)) }
        let orientation = (Fixture.properties(out)["Orientation"] as? Int) ?? 1
        let shown = orientation >= 5 ? [img.height, img.width] : [img.width, img.height]
        XCTAssertEqual(shown, [160, 120])
        // The same on a TIFF, where the pixels are not touched.
        let tif = Fixture.write([Fixture.image()], to: dir.appendingPathComponent("turned.tif"), type: "public.tiff",
                                properties: [kCGImagePropertyOrientation: 6])
        let t = await convert([tif], recipe([ActionStep(.losslessRotate)], format: .tiff, folder: dir.appendingPathComponent("tif")))
        guard let tout = t.results.first?.outputs.first, let timg = image(tout) else { return XCTFail(status(t)) }
        let o2 = (Fixture.properties(tout)["Orientation"] as? Int) ?? 1
        XCTAssertEqual(o2 >= 5 ? [timg.height, timg.width] : [timg.width, timg.height], [160, 120])
        XCTAssertEqual(o2, 3)
    }

    // MARK: Pages of different sizes

    func testPagesOfDifferentSizesBecomeOneAnimation() async {
        let dir = Fixture.tempDir()
        // The second page is taller than the first, the third smaller.
        let pages = [Fixture.image(width: 160, height: 120), Fixture.image(width: 100, height: 240), Fixture.image(width: 40, height: 30)]
        let tif = Fixture.write(pages, to: dir.appendingPathComponent("pages.tif"), type: "public.tiff")
        for format in [OutputFormat.gif, .webp, .jpegXL] {
            let s = await convert([tif], recipe(format: format, folder: dir.appendingPathComponent("out-\(format.rawValue)")))
            guard let out = s.results.first?.outputs.first else { XCTFail("\(format): \(status(s))"); continue }
            if format == .jpegXL {
                XCTAssertEqual(JXLProbe.frameCount(out), 3)
                continue
            }
            XCTAssertEqual(Fixture.frameCount(out), 3, "\(format)")
            // Every frame has the canvas of the first one.
            for frame in 0..<3 {
                let img = image(out, frame: frame)
                XCTAssertEqual([img?.width ?? 0, img?.height ?? 0], [160, 120], "\(format) frame \(frame)")
            }
            // The small page is in the middle, on a transparent ground: it was not enlarged.
            let last = Fixture.pixels(out, frame: 2)
            XCTAssertEqual(last.at(2, 2)[3], 0, "\(format)")
            XCTAssertEqual(last.at(80, 60)[3], 255, "\(format)")
        }
        // In a TIFF the pages keep their own sizes.
        let t = await convert([tif], recipe(format: .tiff, folder: dir.appendingPathComponent("tiff")))
        if let out = t.results.first?.outputs.first {
            XCTAssertEqual((0..<3).map { image(out, frame: $0)?.width ?? 0 }, [160, 100, 40])
        } else { XCTFail(status(t)) }
    }
}
