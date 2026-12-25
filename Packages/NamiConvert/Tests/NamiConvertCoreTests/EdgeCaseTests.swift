import XCTest
import CoreGraphics
import CoreImage
import ImageIO
@testable import NamiConvertCore

/// Cases at the edges of the actions and of the formats: what a filter does to transparency, what
/// stays in the tags, what a value at the end of its range gives.
final class EdgeCaseTests: XCTestCase {
    /// An image of one color, in the space given.
    func solid(_ rgba: [CGFloat], width: Int = 100, height: Int = 100, space: CGColorSpace = Fixture.sRGB) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(colorSpace: space, components: rgba)!)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    func png(_ image: CGImage, _ name: String, in dir: URL) -> URL {
        Fixture.write([image], to: dir.appendingPathComponent("\(name).png"), type: "public.png")
    }

    /// A JPEG with these tags, written as ImageIO writes the tags of a photo.
    func jpeg(_ name: String, in dir: URL, tags: (CGMutableImageMetadata) -> Void) -> URL {
        let md = CGImageMetadataCreateMutable()
        tags(md)
        let url = dir.appendingPathComponent("\(name).jpg")
        let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImageAndMetadata(dest, Fixture.image(), md, nil)
        precondition(CGImageDestinationFinalize(dest))
        return url
    }

    func tag(_ path: String, of url: URL) -> String? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let md = CGImageSourceCopyMetadataAtIndex(src, 0, nil) else { return nil }
        return CGImageMetadataCopyStringValueWithPath(md, nil, path as CFString) as String?
    }

    // MARK: Overlays and filters

    func testAFadedWatermarkKeepsItsColors() async {
        let dir = Fixture.tempDir()
        let mark = png(solid([1, 1, 1, 1], width: 40, height: 40), "mark", in: dir)
        let step = ActionStep(.watermark, params: ["path": .text(mark.path), "opacity": .number(50), "sizing": .text("original"),
                                                   "anchor": .text("topLeft"), "offsetX": .number(0), "offsetY": .number(0)])
        // White at half opacity over white is white.
        guard let onWhite = await apply(step, source: { self.png(self.solid([1, 1, 1, 1]), "white", in: $0) }) else { return }
        XCTAssertGreaterThanOrEqual(onWhite.after.at(20, 20)[0], 253, "\(onWhite.after.at(20, 20))")
        // Over black it gives half of the light: 188 in sRGB values.
        guard let onBlack = await apply(step, source: { self.png(self.solid([0, 0, 0, 1]), "black", in: $0) }) else { return }
        XCTAssertEqual(Double(onBlack.after.at(20, 20)[0]), 188, accuracy: 6, "\(onBlack.after.at(20, 20))")
    }

    func testAFullWatermarkCoversTheWholeImage() async {
        let dir = Fixture.tempDir()
        let mark = png(solid([1, 1, 1, 1], width: 50, height: 50), "mark", in: dir)
        // The offsets are the ones of the action, made for a mark in a corner.
        let step = ActionStep(.watermark, params: ["path": .text(mark.path), "opacity": .number(100), "sizing": .text("stretch")])
        guard let r = await apply(step, source: { self.png(self.solid([0, 0, 0, 1]), "black", in: $0) }) else { return }
        for (x, y) in [(0, 0), (99, 0), (0, 99), (99, 99)] { XCTAssertGreaterThan(r.after.at(x, y)[0], 250, "\(x), \(y)") }
    }

    func testAPresetWrittenByHandShowsWhatTheEngineUses() throws {
        let id = UUID().uuidString
        let json = """
        {"actions": [
          {"id": "\(id)", "kind": "resize", "params": {"mode": "huge", "width": 1e12, "keepRatio": "yes"}},
          {"id": "\(id)", "kind": "shadowsHighlights", "params": {"highlights": -50}}
        ]}
        """
        let recipe = try Recipe(jsonData: Data(json.utf8))
        XCTAssertEqual(Set(recipe.actions.map(\.id)).count, 2)
        XCTAssertEqual(recipe.actions[0].params["mode"], .text("fit"))
        XCTAssertEqual(recipe.actions[0].params["width"], .number(99_999))
        XCTAssertEqual(recipe.actions[0].params["keepRatio"], .bool(true))
        XCTAssertEqual(recipe.actions[1].params["highlights"], .number(0))
    }

    func testNoiseKeepsTheBrightnessAndTheTransparency() async {
        let step = ActionStep(.addNoise, params: ["amount": .number(10)])
        guard let r = await apply(step, source: { self.png(self.solid([0.5, 0.5, 0.5, 1]), "gray", in: $0) }) else { return }
        XCTAssertEqual(r.after.meanRGB[0], r.before.meanRGB[0], accuracy: 3)
        var white = 0
        for i in stride(from: 0, to: r.after.data.count, by: 4) where r.after.data[i] >= 250 { white += 1 }
        XCTAssertLessThan(white, r.after.width * r.after.height / 100, "\(white) white pixels")
        XCTAssertTrue(r.after.differs(from: r.before))
        // The transparent border of a drawing stays transparent.
        guard let t = await apply(step, source: { Fixture.png(in: $0, border: 20, alpha: true) }) else { return }
        XCTAssertEqual(t.after.at(3, 3)[3], 0)
        XCTAssertEqual(t.after.at(80, 60)[3], 255)
    }

    func testACustomMatrixLeavesTheTransparencyAlone() async {
        // Weights that sum to zero, as for the edges: the image stays opaque.
        let edges = ActionStep(.customMatrix, params: ["weights": .text("0,1,0,1,-4,1,0,1,0"), "normalize": .bool(false)])
        guard let r = await apply(edges) else { return }
        XCTAssertEqual(r.after.at(80, 60)[3], 255)
        XCTAssertEqual(r.after.at(5, 5)[3], 255)
        // A bias lightens the colors, not the transparent border.
        let lighter = ActionStep(.customMatrix, params: ["weights": .text("0,0,0,0,1,0,0,0,0"), "bias": .number(0.2)])
        guard let t = await apply(lighter, source: { Fixture.png(in: $0, border: 20, alpha: true) }) else { return }
        XCTAssertEqual(t.after.at(3, 3)[3], 0)
        XCTAssertEqual(t.after.at(80, 60)[3], 255)
        guard let e = await apply(ActionStep(.emboss)) else { return }
        XCTAssertEqual(e.after.at(80, 60)[3], 255)
    }

    /// Whatever the action does to the colors, an opaque photo stays opaque and the transparent
    /// border of a drawing stays transparent. Left out: the actions made to change transparency.
    func testNoColorOrFilterActionTouchesTheTransparency() async {
        let changeAlpha: Set<ActionKind> = [.colorToTransparent, .removeAlpha, .clearTransparent, .extractChannel, .replaceColor]
        // These read around each pixel: along a transparent border they spread it, as they should.
        let spread: Set<ActionKind> = [.gaussianBlur, .boxBlur, .motionBlur, .median, .erodeDilate, .soften, .noiseReduction, .edgeDetect,
                                       .sharpen, .unsharpMask, .enhanceDetails]
        for kind in ActionKind.allCases where [.color, .adjustments, .filters].contains(kind.category) && !changeAlpha.contains(kind) {
            if kind == .assignProfile || kind == .convertProfile { continue }
            guard let r = await apply(ActionStep(kind)) else { continue }
            let holes = stride(from: 3, to: r.after.data.count, by: 4).filter { r.after.data[$0] != 255 }.count
            XCTAssertEqual(holes, 0, "\(kind): \(holes) pixels no longer opaque")
            if spread.contains(kind) { continue }
            guard let t = await apply(ActionStep(kind), source: { Fixture.png(in: $0, border: 20, alpha: true) }) else { continue }
            XCTAssertEqual(t.after.at(3, 3)[3], 0, "\(kind): the transparent border")
            XCTAssertEqual(t.after.at(80, 60)[3], 255, "\(kind): the drawing")
        }
    }

    // MARK: Color

    func testAGrayProfileGivesAGrayPictureInEveryFormat() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        let step = ActionStep(.convertProfile, params: ["profile": .text("genericGray")])
        for format in [OutputFormat.png, .webp, .jpegXL, .heic] {
            let s = await convert([input], recipe([step], format: format, folder: dir.appendingPathComponent(format.rawValue)))
            guard let out = s.results.first?.outputs.first else { XCTFail("\(format): \(s.results.map(\.status))"); continue }
            // The red box and the green one.
            for p in [Fixture.pixels(out).at(20, 100), Fixture.pixels(out).at(135, 100)] {
                XCTAssertLessThanOrEqual(p[0..<3].max()! - p[0..<3].min()!, 8, "\(format): \(p)")
            }
        }
    }

    func testAPhotoWithoutItsProfileKeepsItsColors() async {
        let dir = Fixture.tempDir()
        let input = png(solid([0.8, 0.4, 0.2, 1], space: CGColorSpace(name: CGColorSpace.displayP3)!), "p3", in: dir)
        // The color as sRGB numbers: what a file without a profile is read as.
        let wanted = Fixture.pixels(input).at(50, 50)
        XCTAssertGreaterThan(abs(wanted[0] - 204) + abs(wanted[2] - 51), 12, "the sample is not a Display P3 image: \(wanted)")
        let step = ActionStep(.removeMetadata, params: ["exif": .bool(false), "iptc": .bool(false), "xmp": .bool(false), "colorProfile": .bool(true)])
        for format in [OutputFormat.png, .jpeg, .jpegXL] {
            let s = await convert([input], recipe([step], format: format, folder: dir.appendingPathComponent(format.rawValue)))
            guard let out = s.results.first?.outputs.first else { XCTFail("\(format): \(s.results.map(\.status))"); continue }
            let got = Fixture.pixels(out).at(50, 50)
            for c in 0..<3 { XCTAssertEqual(Double(got[c]), Double(wanted[c]), accuracy: 5, "\(format): \(got) for \(wanted)") }
        }
        // After a conversion to another profile, removing the profile still wins.
        let both = [ActionStep(.convertProfile, params: ["profile": .text("displayP3")]), step]
        let s = await convert([input], recipe(both, format: .png, folder: dir.appendingPathComponent("both")))
        guard let out = s.results.first?.outputs.first else { return XCTFail("\(s.results.map(\.status))") }
        // ImageIO reads a PNG without a profile as sRGB.
        XCTAssertFalse((Fixture.properties(out)["ProfileName"] as? String ?? "").contains("P3"))
        let got = Fixture.pixels(out).at(50, 50)
        for c in 0..<3 { XCTAssertEqual(Double(got[c]), Double(wanted[c]), accuracy: 5, "\(got) for \(wanted)") }
    }

    func testJPEGXLWithLossAtFullQualityIsWritten() async {
        let dir = Fixture.tempDir()
        var r = recipe([], format: .jpegXL, folder: dir.appendingPathComponent("out"))
        r.output.formats.jpegXL.lossless = false
        r.output.formats.jpegXL.quality = 100
        let s = await convert([Fixture.png(in: dir)], r)
        XCTAssertEqual(s.converted, 1, "\(s.results.map(\.status))")
    }

    // MARK: Geometry

    func testCuttingMoreThanTheWidthLeavesNothing() async {
        let dir = Fixture.tempDir()
        let step = ActionStep(.crop, params: ["method": .text("edges"), "left": .number(100), "right": .number(100)])
        let s = await convert([Fixture.png(in: dir)], recipe([step], folder: dir.appendingPathComponent("out")))
        XCTAssertEqual([s.converted, s.failed], [0, 1], "\(s.results.map(\.status))")
    }

    func testAVeryThinImageKeepsOnePixel() async {
        let step = ActionStep(.resize, params: ["mode": .text("fit"), "unit": .text("pixels"), "width": .number(100), "height": .number(100)])
        guard let r = await apply(step, source: { self.png(self.solid([0.2, 0.4, 0.6, 1], width: 600, height: 2), "thin", in: $0) }) else { return }
        XCTAssertEqual([r.after.width, r.after.height], [100, 1])
        XCTAssertEqual(ResizeMath.targetSize(source: CGSize(width: 2, height: 600), mode: "longestSide", unit: "pixels", width: 100, height: 0,
                                             megapixels: 0, keepRatio: true, followOrientation: false, dpi: 72), CGSize(width: 1, height: 100))
    }

    func testEveryPageOfATIFFIsTurnedByItsOwnOrientation() async {
        let dir = Fixture.tempDir()
        let input = Fixture.write([Fixture.image(), Fixture.image()], to: dir.appendingPathComponent("pages.tiff"), type: "public.tiff",
                                  properties: [kCGImagePropertyOrientation: 6], frameProperties: [kCGImagePropertyOrientation: 1])
        let s = await convert([input], recipe([], format: .tiff, folder: dir.appendingPathComponent("out")))
        guard let out = s.results.first?.outputs.first, let src = CGImageSourceCreateWithURL(out as CFURL, nil) else {
            return XCTFail("\(s.results.map(\.status))")
        }
        let sizes = (0..<CGImageSourceGetCount(src)).compactMap { CGImageSourceCreateImageAtIndex(src, $0, nil) }.map { [$0.width, $0.height] }
        XCTAssertEqual(sizes, [[120, 160], [160, 120]])
    }

    func testAFlipIsTheOneThePersonSeesWhateverTheFormat() async {
        // A portrait photo whose orientation stays in its tag.
        let dir = Fixture.tempDir()
        let input = Fixture.jpegWithMetadata(in: dir, orientation: 6)
        let step = ActionStep(.losslessRotate, params: ["transform": .text("flipHorizontal")])
        var shown: [[Int]] = []
        for format in [OutputFormat.jpeg, .tiff] {
            var r = recipe([step], format: format, folder: dir.appendingPathComponent(format.rawValue))
            r.output.autoOrient = false
            let s = await convert([input], r)
            guard let out = s.results.first?.outputs.first,
                  let image = CIImage(contentsOf: out, options: [.applyOrientationProperty: true]),
                  let cg = CIContext().createCGImage(image, from: image.extent) else { XCTFail("\(format): \(s.results.map(\.status))"); continue }
            let p = Fixture.pixels(cg)
            shown.append([p.width, p.height] + [(15, 15), (p.width - 15, 15), (15, p.height - 15), (p.width - 15, p.height - 15)].flatMap { p.at($0.0, $0.1)[0..<3] })
        }
        guard shown.count == 2 else { return }
        XCTAssertEqual(Array(shown[0][0..<2]), [120, 160])
        XCTAssertEqual(Array(shown[1][0..<2]), [120, 160])
        for i in 2..<shown[0].count { XCTAssertEqual(Double(shown[0][i]), Double(shown[1][i]), accuracy: 40, "value \(i): \(shown)") }
    }

    // MARK: Tags

    func testRemovingThePositionRemovesThePlaceNamesToo() async {
        let dir = Fixture.tempDir()
        let props: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 35.01, kCGImagePropertyGPSLatitudeRef: "N",
                                            kCGImagePropertyGPSLongitude: 135.76, kCGImagePropertyGPSLongitudeRef: "E"],
            kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCCity: "Kyoto", kCGImagePropertyIPTCProvinceState: "Kyoto Prefecture",
                                             kCGImagePropertyIPTCCountryPrimaryLocationName: "Japan", kCGImagePropertyIPTCCountryPrimaryLocationCode: "JP",
                                             kCGImagePropertyIPTCSubLocation: "Gion", kCGImagePropertyIPTCKeywords: ["temple"]]
        ]
        let input = Fixture.write([Fixture.image()], to: dir.appendingPathComponent("place.jpg"), type: "public.jpeg", properties: props)
        let places = [kCGImagePropertyIPTCCity, kCGImagePropertyIPTCProvinceState, kCGImagePropertyIPTCCountryPrimaryLocationName,
                      kCGImagePropertyIPTCCountryPrimaryLocationCode, kCGImagePropertyIPTCSubLocation].map { $0 as String }
        let before = Fixture.properties(input)["{IPTC}"] as? [String: Any]
        XCTAssertEqual(places.filter { before?[$0] != nil }, places, "the sample has no place names")
        for asAnAction in [true, false] {
            var r = recipe(asAnAction ? [ActionStep(.removeGPS)] : [], format: .jpeg, folder: dir.appendingPathComponent(asAnAction ? "action" : "setting"))
            r.output.metadata.removeGPS = !asAnAction
            let s = await convert([input], r)
            guard let out = s.results.first?.outputs.first else { XCTFail("\(s.results.map(\.status))"); continue }
            let p = Fixture.properties(out), iptc = p["{IPTC}"] as? [String: Any]
            XCTAssertNil(p["{GPS}"])
            XCTAssertEqual(places.filter { iptc?[$0] != nil }, [])
            XCTAssertEqual(iptc?["Keywords"] as? [String], ["temple"])
        }
    }

    func testAPositionInTheTagsOfAnotherMakerIsRemoved() async {
        let dir = Fixture.tempDir()
        let input = jpeg("drone", in: dir) { md in
            XCTAssertTrue(CGImageMetadataRegisterNamespaceForPrefix(md, "http://www.dji.com/drone-dji/1.0/" as CFString, "drone-dji" as CFString, nil))
            for (name, value) in [("GpsLatitude", "35.01"), ("GpsLongitude", "135.76"), ("FlightYawDegree", "12.5")] {
                XCTAssertTrue(CGImageMetadataSetValueWithPath(md, nil, "drone-dji:\(name)" as CFString, value as CFString), name)
            }
        }
        XCTAssertEqual(tag("drone-dji:GpsLatitude", of: input), "35.01", "the sample has no position")
        var r = recipe([], format: .jpeg, folder: dir.appendingPathComponent("out"))
        r.output.metadata.removeGPS = true
        let s = await convert([input], r)
        guard let out = s.results.first?.outputs.first else { return XCTFail("\(s.results.map(\.status))") }
        XCTAssertNil(tag("drone-dji:GpsLatitude", of: out))
        XCTAssertNil(tag("drone-dji:GpsLongitude", of: out))
        XCTAssertEqual(tag("drone-dji:FlightYawDegree", of: out), "12.5")
    }

    func testShiftingTheDateMovesEveryDateAndKeepsItsForm() async {
        let dir = Fixture.tempDir()
        let dates = ["xmp:CreateDate", "xmp:ModifyDate", "photoshop:DateCreated"]
        let input = jpeg("dated", in: dir) { md in
            for path in dates { XCTAssertTrue(CGImageMetadataSetValueWithPath(md, nil, path as CFString, "2020-01-02T03:04:05+09:00" as CFString), path) }
            XCTAssertTrue(CGImageMetadataSetValueMatchingImageProperty(md, kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal,
                                                                       "2020:01:02 03:04:05" as CFString))
        }
        // ImageIO writes these dates in a form of its own for each tag and format: each keeps the form it has.
        XCTAssertEqual(tag("xmp:CreateDate", of: input), "2020-01-02T03:04:05+09:00", "the sample has no date with a time zone")
        let step = ActionStep(.shiftDate, params: ["days": .number(1), "hours": .number(2)])
        let s = await convert([input], recipe([step], format: .jpeg, folder: dir.appendingPathComponent("out")))
        guard let out = s.results.first?.outputs.first else { return XCTFail("\(s.results.map(\.status))") }
        XCTAssertEqual((Fixture.properties(out)["{Exif}"] as? [String: Any])?["DateTimeOriginal"] as? String, "2020:01:03 05:04:05")
        for path in dates {
            XCTAssertEqual(tag(path, of: out), tag(path, of: input).flatMap { MetadataBlocks.shifted($0, by: 26 * 3_600) }, path)
        }
    }

    func testADateMovesOnTheClockItShows() {
        XCTAssertEqual(MetadataBlocks.shifted("2020:01:02 03:04:05", by: 3_600), "2020:01:02 04:04:05")
        XCTAssertEqual(MetadataBlocks.shifted("2020-12-31T23:30:00+09:00", by: 3_600), "2021-01-01T00:30:00+09:00")
        XCTAssertEqual(MetadataBlocks.shifted("2020-01-02T03:04:05.250Z", by: -86_400), "2020-01-01T03:04:05.250Z")
        XCTAssertEqual(MetadataBlocks.shifted("2020-01-02T03:04", by: 60), "2020-01-02T03:05")
        XCTAssertEqual(MetadataBlocks.shifted("2020-01-02", by: 86_400), "2020-01-03")
        XCTAssertNil(MetadataBlocks.shifted("yesterday", by: 60))
    }
}
