import XCTest
import ImageIO
@testable import NamiConvertCore

/// At least one test for every action, on images generated here.
final class GeometryActionTests: XCTestCase {
    func testResize() async {
        guard let r = await apply(ActionStep(.resize, params: ["width": .number(80), "height": .number(80)])) else { return }
        XCTAssertEqual([r.after.width, r.after.height], [80, 60])
    }
    func testCrop() async {
        guard let r = await apply(ActionStep(.crop, params: ["x": .number(10), "y": .number(5), "width": .number(50), "height": .number(40)])) else { return }
        XCTAssertEqual([r.after.width, r.after.height], [50, 40])
        XCTAssertEqual(r.after.at(0, 0), r.before.at(10, 5))
    }
    func testAutoCrop() async {
        guard let r = await apply(ActionStep(.autoCrop), source: { Fixture.png(in: $0, border: 10) }) else { return }
        XCTAssertEqual([r.after.width, r.after.height], [140, 100])
    }
    func testCanvasResize() async {
        guard let r = await apply(ActionStep(.canvasResize, params: ["width": .number(20), "height": .number(40)])) else { return }
        XCTAssertEqual([r.after.width, r.after.height], [180, 160])
        XCTAssertEqual(r.after.at(0, 0), [255, 255, 255, 255])
    }
    func testRotate() async {
        guard let r = await apply(ActionStep(.rotate, params: ["angle": .number(90)])) else { return }
        XCTAssertEqual([r.after.width, r.after.height], [120, 160])
        // Clockwise: the bottom left corner goes to the top left.
        XCTAssertEqual(r.after.at(5, 5), r.before.at(5, 114))
        guard let r2 = await apply(ActionStep(.rotate, params: ["angle": .number(30), "autoCrop": .bool(true)])) else { return }
        XCTAssertLessThan(r2.after.width, 160)
        XCTAssertEqual(Double(r2.after.width) / Double(r2.after.height), 160.0 / 120.0, accuracy: 0.05)
    }
    func testMirror() async {
        guard let r = await apply(ActionStep(.mirror)) else { return }
        XCTAssertEqual(r.after.at(0, 60), r.before.at(159, 60))
    }
    func testAutoOrient() async {
        let dir = Fixture.tempDir()
        let input = Fixture.jpegWithMetadata(in: dir, orientation: 6)
        var rec = recipe([ActionStep(.autoOrient)], folder: dir.appendingPathComponent("out"))
        rec.output.autoOrient = false
        let s = await convert([input], rec)
        let p = Fixture.pixels(s.results[0].outputs[0])
        XCTAssertEqual([p.width, p.height], [120, 160])
        XCTAssertEqual(Fixture.properties(s.results[0].outputs[0])["Orientation"] as? Int ?? 1, 1)
    }
    func testLosslessRotate() async {
        let dir = Fixture.tempDir()
        let input = Fixture.jpegWithMetadata(in: dir)
        let s = await convert([input], recipe([ActionStep(.losslessRotate)], format: .jpeg, folder: dir.appendingPathComponent("out")))
        let out = s.results[0].outputs[0]
        XCTAssertEqual(Fixture.properties(out)["Orientation"] as? Int, 6)
        // Pixels not recompressed: same stored size and same image data.
        XCTAssertEqual(Fixture.properties(out)["PixelWidth"] as? Int, 160)
        XCTAssertFalse(Fixture.pixels(input).differs(from: Fixture.pixels(out), by: 0))
    }
    func testAddBorder() async {
        guard let r = await apply(ActionStep(.addBorder, params: ["width": .number(10), "color": .color(.black)])) else { return }
        XCTAssertEqual([r.after.width, r.after.height], [180, 140])
        XCTAssertEqual(r.after.at(2, 2), [0, 0, 0, 255])
    }
    func testRoundCorners() async {
        guard let r = await apply(ActionStep(.roundCorners, params: ["radius": .number(30)])) else { return }
        XCTAssertEqual(r.after.at(0, 0)[3], 0)
        XCTAssertEqual(r.after.at(80, 60)[3], 255)
    }
}

final class ColorActionTests: XCTestCase {
    func testGrayscale() async {
        guard let r = await apply(ActionStep(.grayscale)) else { return }
        let p = r.after.at(10, 110)
        XCTAssertEqual(p[0], p[1], accuracy: 1); XCTAssertEqual(p[1], p[2], accuracy: 1)
    }
    func testReduceColors() async {
        guard let r = await apply(ActionStep(.reduceColors, params: ["colors": .number(8)])) else { return }
        var set = Set<[Int]>()
        for y in 0..<r.after.height { for x in 0..<r.after.width { set.insert(Array(r.after.at(x, y).prefix(3))) } }
        XCTAssertLessThanOrEqual(set.count, 8)
    }
    /// Many parts of the picture are dithered together: the pixels are the ones that come out one after the other.
    func testReduceColorsGivesTheSamePixelsInParallel() {
        for (width, height, dither) in [(1, 1, true), (1, 200, true), (300, 1, true), (255, 64, true), (193, 65, true),
                                        (257, 129, true), (700, 331, true), (1_031, 130, true), (700, 331, false)] {
            // Colors that change from a pixel to the next, some of them on a transparent ground.
            var seed: UInt32 = 7
            func random(_ n: Int) -> Int { seed = seed &* 1_664_525 &+ 1_013_904_223; return Int(seed >> 16) % n }
            var data = [UInt8]()
            for y in 0..<height {
                for x in 0..<width {
                    let alpha = (x / 40 + y / 30) % 4 == 3 ? random(256) : 255
                    for c in 0..<3 { data.append(UInt8(((x * (c + 1) + y * (3 - c)) / 6 % 200 + random(56)) * alpha / 255)) }
                    data.append(UInt8(alpha))
                }
            }
            let picture = ImageToolkit.Pixels(width: width, height: height, data: data, space: ColorSpaces.sRGB)
            var reduced = picture
            Quantizer.reduce(&reduced, colors: 12, dither: dither)
            let palette = Quantizer.palette(of: picture, colors: 12)
            XCTAssertTrue(reduced.data == reducedOneByOne(picture, palette, dither: dither), "\(width) x \(height), dithering \(dither)")
        }
    }

    private func reducedOneByOne(_ p: ImageToolkit.Pixels, _ palette: Quantizer.Palette, dither: Bool) -> [UInt8] {
        var data = p.data
        var row = [Int](repeating: 0, count: (p.width + 2) * 3), next = row
        for y in 0..<p.height {
            for x in 0..<p.width {
                let o = (y * p.width + x) * 4
                var rgb = [Int(data[o]), Int(data[o + 1]), Int(data[o + 2])]
                if dither { for c in 0..<3 { rgb[c] = min(max(rgb[c] + row[(x + 1) * 3 + c] / 16, 0), 255) } }
                let color = palette.colors[Int(palette.nearest[Quantizer.key(rgb[0], rgb[1], rgb[2])])]
                let new = [color.0, color.1, color.2]
                for c in 0..<3 {
                    data[o + c] = UInt8(min(new[c], Int(data[o + 3])))
                    let error = rgb[c] - new[c]
                    row[(x + 2) * 3 + c] += error * 7
                    next[x * 3 + c] += error * 3
                    next[(x + 1) * 3 + c] += error * 5
                    next[(x + 2) * 3 + c] += error
                }
            }
            row = next
            next = [Int](repeating: 0, count: next.count)
        }
        return data
    }

    func testBitDepth() async {
        guard let r = await apply(ActionStep(.bitDepth, params: ["depth": .text("16")])) else { return }
        XCTAssertEqual(Fixture.properties(r.output)["Depth"] as? Int, 16)
    }
    func testReplaceColor() async {
        guard let r = await apply(ActionStep(.replaceColor, params: ["source": .color(RGBAColor(red: 1, green: 0, blue: 0)),
                                                                     "target": .color(RGBAColor(red: 0, green: 0, blue: 1)),
                                                                     "tolerance": .number(10)])) else { return }
        XCTAssertEqual(r.before.at(10, 110), [255, 0, 0, 255])
        XCTAssertEqual(r.after.at(10, 110), [0, 0, 255, 255])
    }
    func testColorToTransparent() async {
        guard let r = await apply(ActionStep(.colorToTransparent, params: ["color": .color(RGBAColor(red: 1, green: 0, blue: 0))])) else { return }
        XCTAssertEqual(r.after.at(10, 110)[3], 0)
        XCTAssertEqual(r.after.at(80, 40)[3], 255)
    }
    func testSwapChannels() async {
        guard let r = await apply(ActionStep(.swapChannels)) else { return }
        XCTAssertEqual(r.after.at(10, 110), [0, 0, 255, 255])
    }
    func testInvert() async {
        guard let r = await apply(ActionStep(.invert)) else { return }
        XCTAssertEqual(r.after.at(10, 110), [0, 255, 255, 255])
    }
    func testSepia() async {
        guard let r = await apply(ActionStep(.sepia)) else { return }
        XCTAssertTrue(r.after.differs(from: r.before))
        let p = r.after.at(50, 60)
        XCTAssertGreaterThanOrEqual(p[0], p[2])
    }
    func testThreshold() async {
        guard let r = await apply(ActionStep(.threshold)) else { return }
        for i in stride(from: 0, to: r.after.data.count, by: 4) {
            XCTAssertTrue(r.after.data[i] == 0 || r.after.data[i] == 255)
        }
    }
    func testConvertProfile() async {
        guard let r = await apply(ActionStep(.convertProfile, params: ["profile": .text("displayP3")])) else { return }
        XCTAssertTrue((Fixture.properties(r.output)["ProfileName"] as? String ?? "").contains("P3"))
        // The color stays the same to the eye.
        XCTAssertEqual(r.after.at(10, 110)[0], 255, accuracy: 2)
    }
    func testAssignProfile() async throws {
        guard let r = await apply(ActionStep(.assignProfile, params: ["profile": .text("adobeRGB")])) else { return }
        XCTAssertTrue((Fixture.properties(r.output)["ProfileName"] as? String ?? "").contains("Adobe"))
        /// The numbers a file holds, whatever its profile says they are.
        func numbers(_ url: URL) throws -> [UInt8] {
            let image = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
            let bytes = try XCTUnwrap(image.dataProvider?.data) as Data, pixel = image.bitsPerPixel / 8
            return (0..<image.height).flatMap { y in (0..<image.width).flatMap { x in (0..<3).map { bytes[y * image.bytesPerRow + x * pixel + $0] } } }
        }
        // The sample is in sRGB: its colors are its numbers.
        let before = r.before.data.indices.filter { $0 % 4 != 3 }.map { r.before.data[$0] }, after = try numbers(r.output)
        XCTAssertEqual(before.count, after.count)
        XCTAssertLessThanOrEqual(zip(before, after).map { abs(Int($0) - Int($1)) }.max() ?? 255, 1)
        // They are numbers of a file: what an exposure has taken beyond white is white.
        let dir = Fixture.tempDir()
        let white = dir.appendingPathComponent("white.png")
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0, space: Fixture.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        _ = Fixture.write([try XCTUnwrap(ctx.makeImage())], to: white, type: "public.png")
        func exposure(_ stops: Double) -> ActionStep { ActionStep(.exposure, params: ["stops": .number(stops)]) }
        let chain = [exposure(2), ActionStep(.assignProfile, params: ["profile": .text("sRGB")]), exposure(-2)]
        let s = await convert([white], recipe(chain, folder: dir.appendingPathComponent("out")))
        // A quarter of the light of white.
        XCTAssertEqual(Int(try numbers(try XCTUnwrap(s.results.first?.outputs.first))[0]), 137, accuracy: 1)
    }
}

final class AdjustmentActionTests: XCTestCase {
    static func lowContrast(_ dir: URL) -> URL {
        let ctx = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: Fixture.sRGB,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for x in 0..<64 {
            let v = (100 + Double(x) * 50 / 63) / 255
            ctx.setFillColor(CGColor(srgbRed: v, green: v * 0.9, blue: v * 0.8, alpha: 1))
            ctx.fill(CGRect(x: x, y: 0, width: 1, height: 64))
        }
        return Fixture.write([ctx.makeImage()!], to: dir.appendingPathComponent("low.png"), type: "public.png")
    }

    func testBrightnessContrast() async {
        guard let r = await apply(ActionStep(.brightnessContrast, params: ["brightness": .number(50)])) else { return }
        XCTAssertGreaterThan(r.after.meanRGB[0], r.before.meanRGB[0] + 20)
    }
    func testGamma() async {
        guard let r = await apply(ActionStep(.gamma, params: ["gamma": .number(2)])) else { return }
        XCTAssertGreaterThan(r.after.meanRGB[1], r.before.meanRGB[1] + 10)
    }
    func testExposure() async {
        guard let r = await apply(ActionStep(.exposure, params: ["stops": .number(1)])) else { return }
        XCTAssertGreaterThan(r.after.meanRGB[2], r.before.meanRGB[2] + 10)
    }
    func testHueSaturationLightness() async {
        guard let r = await apply(ActionStep(.hueSaturationLightness, params: ["saturation": .number(-100)])) else { return }
        let p = r.after.at(10, 110)
        XCTAssertEqual(p[0], p[1], accuracy: 3)
    }
    func testVibrance() async {
        guard let r = await apply(ActionStep(.vibrance, params: ["amount": .number(100)])) else { return }
        XCTAssertTrue(r.after.differs(from: r.before))
    }
    func testLevels() async {
        guard let r = await apply(ActionStep(.levels, params: ["inputWhite": .number(128)])) else { return }
        XCTAssertGreaterThan(r.after.meanRGB[0], r.before.meanRGB[0] + 10)
        XCTAssertEqual(ToneMath.levels(64, inBlack: 0, inWhite: 128, gamma: 1, outBlack: 0, outWhite: 255), 127)
    }
    func testCurves() async {
        guard let r = await apply(ActionStep(.curves, params: ["points": .text("0,0; 128,200; 255,255")])) else { return }
        XCTAssertGreaterThan(r.after.meanRGB[0], r.before.meanRGB[0])
    }
    func testAutoLevels() async {
        guard let r = await apply(ActionStep(.autoLevels), source: Self.lowContrast) else { return }
        XCTAssertLessThan(r.after.at(0, 10)[0], 10)
        XCTAssertGreaterThan(r.after.at(63, 10)[2], 245)
    }
    func testAutoContrast() async {
        guard let r = await apply(ActionStep(.autoContrast), source: Self.lowContrast) else { return }
        XCTAssertLessThan(r.after.at(0, 10)[2], r.before.at(0, 10)[2])
        XCTAssertGreaterThan(r.after.at(63, 10)[0], 245)
    }
    func testEqualize() async {
        guard let r = await apply(ActionStep(.equalize), source: Self.lowContrast) else { return }
        XCTAssertGreaterThan(r.after.at(63, 10)[0], 240)
    }
    func testColorBalance() async {
        guard let r = await apply(ActionStep(.colorBalance, params: ["red": .number(60)])) else { return }
        XCTAssertGreaterThan(r.after.meanRGB[0], r.before.meanRGB[0] + 20)
        XCTAssertEqual(r.after.meanRGB[1], r.before.meanRGB[1], accuracy: 1)
    }
    func testTemperatureTint() async {
        guard let r = await apply(ActionStep(.temperatureTint, params: ["temperature": .number(60)])) else { return }
        let before = r.before.meanRGB, after = r.after.meanRGB
        XCTAssertGreaterThan(after[0] / max(after[2], 1), before[0] / max(before[2], 1))
    }
    func testShadowsHighlights() async {
        guard let r = await apply(ActionStep(.shadowsHighlights, params: ["shadows": .number(100)])) else { return }
        XCTAssertTrue(r.after.differs(from: r.before))
    }
    func testPosterize() async {
        guard let r = await apply(ActionStep(.posterize, params: ["levels": .number(2)])) else { return }
        for i in stride(from: 0, to: r.after.data.count, by: 4) { XCTAssertTrue([0, 255].contains(r.after.data[i])) }
    }
    func testSolarize() async {
        guard let r = await apply(ActionStep(.solarize)) else { return }
        XCTAssertEqual(r.after.at(10, 110)[0], 0)
    }
}

final class FilterActionTests: XCTestCase {
    func check(_ step: ActionStep) async {
        guard let r = await apply(step) else { return }
        XCTAssertTrue(r.after.differs(from: r.before), "\(step.kind) did not change the image")
        XCTAssertEqual([r.after.width, r.after.height], [160, 120])
        // The edges do not become transparent.
        XCTAssertEqual(r.after.at(0, 0)[3], 255)
    }
    func testGaussianBlur() async { await check(ActionStep(.gaussianBlur)) }
    func testBoxBlur() async { await check(ActionStep(.boxBlur, params: ["size": .text("7")])) }
    func testMotionBlur() async { await check(ActionStep(.motionBlur)) }
    func testSharpen() async { await check(ActionStep(.sharpen)) }
    func testUnsharpMask() async {
        await check(ActionStep(.unsharpMask, params: ["amount": .number(150)]))
        await check(ActionStep(.unsharpMask, params: ["amount": .number(150), "threshold": .number(4)]))
    }
    func testMedian() async {
        guard let r = await apply(ActionStep(.median)) else { return }
        // The isolated white dot disappears.
        let y = 59, x = 10
        XCTAssertEqual(r.before.at(x, y)[0], 255)
        XCTAssertLessThan(r.after.at(x, y)[0], 250)
    }
    func testNoiseReduction() async { await check(ActionStep(.noiseReduction, params: ["level": .number(100)])) }
    func testAddNoise() async { await check(ActionStep(.addNoise, params: ["amount": .number(40)])) }
    func testEmboss() async { await check(ActionStep(.emboss)) }
    func testEdgeDetect() async { await check(ActionStep(.edgeDetect)) }
    func testErodeDilate() async {
        await check(ActionStep(.erodeDilate, params: ["radius": .number(2)]))
        await check(ActionStep(.erodeDilate, params: ["operation": .text("dilate"), "radius": .number(2)]))
    }
    func testCustomMatrix() async {
        await check(ActionStep(.customMatrix))
        // Identity matrix: the image does not change.
        guard let r = await apply(ActionStep(.customMatrix, params: ["weights": .text("0,0,0,0,1,0,0,0,0")])) else { return }
        XCTAssertFalse(r.after.differs(from: r.before))
    }
}

final class OverlayActionTests: XCTestCase {
    func testWatermark() async {
        let dir = Fixture.tempDir()
        let mark = Fixture.write([Fixture.image(width: 40, height: 20)], to: dir.appendingPathComponent("mark.png"), type: "public.png")
        guard let r = await apply(ActionStep(.watermark, params: ["path": .text(mark.path), "opacity": .number(100),
                                                                  "sizing": .text("original"), "anchor": .text("topLeft"),
                                                                  "offsetX": .number(0), "offsetY": .number(0)]),
                                  source: { Fixture.png(in: $0, alpha: true) }) else { return }
        XCTAssertEqual(r.after.at(39, 19)[3], 255)
        XCTAssertEqual(r.before.at(60, 40)[3], r.after.at(60, 40)[3])
        guard let tiled = await apply(ActionStep(.watermark, params: ["path": .text(mark.path), "sizing": .text("tile")])) else { return }
        XCTAssertTrue(tiled.after.differs(from: tiled.before))
    }
    func testText() async {
        guard let r = await apply(ActionStep(.text, params: ["text": .text("Nami {width}"), "size": .number(30), "color": .color(.black)])) else { return }
        XCTAssertTrue(r.after.differs(from: r.before))
    }
    func testMask() async {
        guard let r = await apply(ActionStep(.mask, params: ["feather": .number(0)])) else { return }
        XCTAssertEqual(r.after.at(0, 0)[3], 0)
        XCTAssertEqual(r.after.at(80, 60)[3], 255)
    }
}

final class MetadataActionTests: XCTestCase {
    func run(_ step: ActionStep, format: OutputFormat = .jpeg) async -> [String: Any] {
        let dir = Fixture.tempDir()
        let input = Fixture.jpegWithMetadata(in: dir)
        let s = await convert([input], recipe([step], format: format, folder: dir.appendingPathComponent("out")))
        guard let out = s.results.first?.outputs.first else { XCTFail("the conversion failed"); return [:] }
        return Fixture.properties(out)
    }
    func testRemoveMetadata() async {
        let p = await run(ActionStep(.removeMetadata))
        XCTAssertNil((p["{TIFF}"] as? [String: Any])?["Make"])
        XCTAssertNil(p["{IPTC}"])
        XCTAssertNil(p["{GPS}"])
    }
    func testRemoveGPS() async {
        let p = await run(ActionStep(.removeGPS))
        XCTAssertNil(p["{GPS}"])
        XCTAssertEqual((p["{TIFF}"] as? [String: Any])?["Make"] as? String, "MakerX")
    }
    func testEditIPTC() async {
        let p = await run(ActionStep(.editIPTC, params: ["keywords": .text("gamma"), "copyright": .text("Nami")]))
        let iptc = p["{IPTC}"] as? [String: Any]
        XCTAssertEqual(iptc?["Keywords"] as? [String], ["alpha", "beta", "gamma"])
        XCTAssertEqual(iptc?["CopyrightNotice"] as? String, "Nami")
    }
    func testShiftDate() async {
        let p = await run(ActionStep(.shiftDate, params: ["days": .number(1), "hours": .number(2)]))
        XCTAssertEqual((p["{Exif}"] as? [String: Any])?["DateTimeOriginal"] as? String, "2020:01:03 05:04:05")
    }
    func testSetResolution() async {
        let p = await run(ActionStep(.setResolution, params: ["dpi": .number(300)]))
        XCTAssertEqual(p["DPIWidth"] as? Double ?? Double(p["DPIWidth"] as? Int ?? 0), 300)
    }
}
