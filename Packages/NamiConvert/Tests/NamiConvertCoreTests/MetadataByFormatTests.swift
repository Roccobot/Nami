import XCTest
import ImageIO
@testable import NamiConvertCore

/// What every output format keeps of the metadata of the original.
final class MetadataByFormatTests: XCTestCase {
    private func value(_ properties: [String: Any], _ dictionary: CFString, _ key: CFString) -> Any? {
        (properties[dictionary as String] as? [String: Any])?[key as String]
    }

    func testEveryFormatButGIFKeepsCameraDatePlaceAndRights() async throws {
        let dir = Fixture.tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = Fixture.jpegWithMetadata(in: dir)
        for format in OutputFormat.writableFormats {
            let folder = dir.appendingPathComponent("out-\(format.rawValue)", isDirectory: true)
            let summary = await convert([source], recipe(format: format, folder: folder))
            let url = try XCTUnwrap(summary.results.first?.outputs.first, "\(format)")
            let p = Fixture.properties(url)
            let make = value(p, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFMake) as? String
            let taken = value(p, kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal) as? String
            let latitude = value(p, kCGImagePropertyGPSDictionary, kCGImagePropertyGPSLatitude) as? Double
            let rights = value(p, kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCCopyrightNotice) as? String
            let keywords = value(p, kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCKeywords) as? [String]
            if format == .gif {
                // A GIF has no place for them.
                XCTAssertNil(make, "\(format)")
                XCTAssertNil(latitude, "\(format)")
                continue
            }
            XCTAssertEqual(make, "MakerX", "\(format)")
            XCTAssertEqual(taken, "2020:01:02 03:04:05", "\(format)")
            XCTAssertEqual(latitude ?? 0, 44.5, accuracy: 0.001, "\(format)")
            XCTAssertEqual(rights, "CC", "\(format)")
            XCTAssertEqual(keywords ?? [], ["alpha", "beta"], "\(format)")
        }
    }

    func testThePlaceIsRemovedInEveryFormat() async throws {
        let dir = Fixture.tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = Fixture.jpegWithMetadata(in: dir)
        for format in OutputFormat.writableFormats where format != .gif {
            let folder = dir.appendingPathComponent("out-\(format.rawValue)", isDirectory: true)
            var r = recipe(format: format, folder: folder)
            r.output.metadata.removeGPS = true
            let summary = await convert([source], r)
            let url = try XCTUnwrap(summary.results.first?.outputs.first, "\(format)")
            let p = Fixture.properties(url)
            XCTAssertNil(value(p, kCGImagePropertyGPSDictionary, kCGImagePropertyGPSLatitude), "\(format)")
            // The rest stays.
            XCTAssertEqual(value(p, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFMake) as? String, "MakerX", "\(format)")
        }
    }
}
