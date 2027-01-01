import XCTest
import CoreGraphics
import ImageIO
import NamiConvertCore
@testable import NamiAnnotateCore

/// The copies on the disk, made from originals written here.
final class CopyTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")
    private let converter = NamiConverter()

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("NamiAnnotateTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func original(_ name: String, _ image: CGImage, _ properties: [CFString: Any] = [:]) throws -> URL {
        let url = folder.appendingPathComponent(name), type = url.pathExtension == "png" ? "public.png" : url.pathExtension == "tiff" ? "public.tiff" : "public.jpeg"
        let d = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, type as CFString, 1, nil))
        CGImageDestinationAddImage(d, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(d))
        return url
    }

    private func open(_ url: URL) throws -> (CGImage, [CFString: Any]) {
        let s = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        return (try XCTUnwrap(CGImageSourceCreateImageAtIndex(s, 0, nil)), CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any] ?? [:])
    }

    private func overlay(_ source: EditSource, _ marks: [Mark] = Sample.marks()) throws -> EditSource.Overlay? {
        Finish.overlay(marks, pictures: Pictures(), tones: Photo(try source.original()).tones)
    }

    func testTheCopyIsWhatTheScreenShows() throws {
        let source = try EditSource(url: original("Foto.png", DrawingTests.opaque(1500, 1000)), converter: converter)
        let photo = Photo(try source.original()), seen = Sample.drawn(Sample.marks(), on: photo, side: 1500)
        for (format, limit) in [(EditedFormat.png, 0.5), (.webp(lossless: true, quality: 90), 0.5), (.webp(lossless: false, quality: 90), 3)] {
            let url = folder.appendingPathComponent("Foto_modificata.\(format.fileExtension)")
            try source.write([], general: GeneralSettings(), format: format, to: url, overlay: overlay(source))
            let copy = try open(url).0
            XCTAssertEqual(copy.width, 1500)
            XCTAssertEqual(copy.height, 1000)
            let d = Sample.difference(copy, seen)
            print("COPY \(format): difference \(d)")
            XCTAssertLessThan(d, limit)
        }
    }

    func testAnOriginalIsNeverWritten() throws {
        let url = try original("Foto.png", Sample.photo(300, 200)), bytes = try Data(contentsOf: url)
        let date = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
        let source = try EditSource(url: url, converter: converter)
        let link = folder.appendingPathComponent("Collegamento.png"), hard = folder.appendingPathComponent("Gemello.png"), alias = folder.appendingPathComponent("Alias.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        try FileManager.default.linkItem(at: url, to: hard)
        try URL.writeBookmarkData(url.bookmarkData(options: .suitableForBookmarkFile), to: alias)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("x"), withIntermediateDirectories: true)
        for place in [url, folder.appendingPathComponent("foto.PNG"), folder.appendingPathComponent("./x/../Foto.png"), link, hard, alias] {
            XCTAssertThrowsError(try source.write([], general: GeneralSettings(), format: .png, to: place, overlay: overlay(source)), place.lastPathComponent) {
                XCTAssertEqual($0 as? EditedImageError, .wouldReplaceOriginal, "\(place.path): \($0)")
            }
        }
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date, date)
    }

    func testACopyIsMadeAgainInItsPlace() throws {
        let source = try EditSource(url: original("Foto.png", DrawingTests.opaque(300, 200)), converter: converter), url = folder.appendingPathComponent("Copia.png")
        try source.write([], general: GeneralSettings(), format: .png, to: url, overlay: nil)
        let first = try Data(contentsOf: url)
        try source.write([], general: GeneralSettings(), format: .png, to: url, overlay: overlay(source))
        XCTAssertNotEqual(try Data(contentsOf: url), first)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["Copia.png", "Foto.png"], "nothing is left beside the copy")
    }

    func testSixteenBitsStayInPNG() throws {
        let source = try EditSource(url: original("Foto.tiff", Sample.photo(600, 400, deep: true)), converter: converter), url = folder.appendingPathComponent("Copia.png")
        try source.write([], general: GeneralSettings(), format: .png, to: url, overlay: overlay(source))
        XCTAssertEqual(try open(url).0.bitsPerComponent, 16)
        let light = folder.appendingPathComponent("Copia.webp")
        try source.write([], general: GeneralSettings(), format: .webp(lossless: true, quality: 90), to: light, overlay: overlay(source))
        XCTAssertEqual(try open(light).0.bitsPerComponent, 8)
    }

    func testTheProfileStaysAndARedIsTheSameRed() throws {
        let p3 = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3)), source = try EditSource(url: original("Foto.png", Sample.photo(600, 400, space: p3)), converter: converter)
        let mark = Sample.mark(.rectangle, 0.5, 0.33, 0.3, 0.3) { $0.fillAlpha = 1 }, url = folder.appendingPathComponent("Copia.png")
        try source.write([], general: GeneralSettings(), format: .png, to: url, overlay: overlay(source, [mark]))
        let copy = try open(url).0
        XCTAssertEqual(copy.colorSpace?.name, CGColorSpace.displayP3)
        for (a, b) in zip(Sample.pixel(copy, 300, 200), [0xFF, 0x4C, 0x3F, 0xFF]) { XCTAssertEqual(a, b, accuracy: 2) }
    }

    func testHolesStayHoles() throws {
        let source = try EditSource(url: original("Foto.png", Sample.photo(600, 400, hole: true)), converter: converter), url = folder.appendingPathComponent("Copia.png")
        try source.write([], general: GeneralSettings(), format: .png, to: url, overlay: overlay(source, [Sample.mark(.rectangle, 0.2, 0.2, 0.1, 0.1)]))
        XCTAssertEqual(Sample.pixel(try open(url).0, 330, 200)[3], 0)
    }

    func testMetadataAndDatesFollowTheGeneralSettings() throws {
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 44.4, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 12.2, kCGImagePropertyGPSLongitudeRef: "E"]
        let url = try original("Foto.jpg", Sample.photo(300, 200), [kCGImagePropertyGPSDictionary: gps, kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "Fotocamera"], kCGImagePropertyOrientation: 6])
        let old = Date(timeIntervalSince1970: 1_500_000_000)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: url.path)
        let source = try EditSource(url: url, converter: converter), copy = folder.appendingPathComponent("Copia.png")
        XCTAssertEqual(source.pixelSize, CGSize(width: 200, height: 300), "the picture is straight")
        var general = GeneralSettings()
        general.keepFileDates = true
        try source.write([], general: general, format: .png, to: copy, overlay: overlay(source))
        let (image, properties) = try open(copy)
        XCTAssertEqual(image.width, 200)
        XCTAssertEqual(properties[kCGImagePropertyOrientation] as? Int ?? 1, 1)
        XCTAssertEqual((properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel] as? String, "Fotocamera")
        XCTAssertEqual((properties[kCGImagePropertyGPSDictionary] as? [CFString: Any])?[kCGImagePropertyGPSLatitude] as? Double ?? 0, 44.4, accuracy: 0.001)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: copy.path)[.modificationDate] as? Date, old)
    }

    func testTheModulesChangeThePictureAndNotTheMarks() throws {
        let source = try EditSource(url: original("Foto.png", DrawingTests.opaque(600, 400)), converter: converter), url = folder.appendingPathComponent("Copia.png")
        var adjustments = Adjustments(), gray = adjustments[.grayscale]
        gray.isEnabled = true
        adjustments[.grayscale] = gray
        let mark = Sample.mark(.rectangle, 0.5, 0.33, 0.3, 0.3) { $0.fillAlpha = 1 }
        try source.write(adjustments.active, general: GeneralSettings(), format: .png, to: url, overlay: overlay(source, [mark]))
        let copy = try open(url).0, corner = Sample.pixel(copy, 20, 20)
        XCTAssertEqual(corner[0], corner[2], accuracy: 1)
        XCTAssertEqual(Sample.pixel(copy, 300, 200)[0], 0xFF, accuracy: 1)
        let quick = try source.quickAdjusted(adjustments.active, maxSide: 300), exact = try source.adjusted(adjustments.active, maxSide: 300)
        XCTAssertLessThan(Sample.difference(quick, exact), 3)
    }
}
