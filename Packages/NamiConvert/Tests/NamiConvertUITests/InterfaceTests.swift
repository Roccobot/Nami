import XCTest
import CoreGraphics
import ImageIO
@testable import NamiConvertCore
@testable import NamiConvertUI

/// Texts and logic of the window that need no screen.
final class InterfaceTests: XCTestCase {
    private func table(_ bundle: Bundle, _ language: String) throws -> [String: String] {
        let path = try XCTUnwrap(bundle.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: language),
                                 "no \(language) texts in \(bundle.bundlePath)")
        return try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String])
    }

    /// The `%` placeholders of a text, sorted: a translation moves them, it does not change them.
    private func placeholders(_ text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "%(?:(\\d+)\\$)?(?:\\.\\d+)?(ld|lld|d|@|f|%)")
        var found: [String] = []
        var unnamed = 0
        for m in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            let kind = (text as NSString).substring(with: m.range(at: 2))
            if kind == "%" { continue }
            let position: Int
            if m.range(at: 1).location != NSNotFound {
                position = Int((text as NSString).substring(with: m.range(at: 1))) ?? 0
            } else {
                unnamed += 1
                position = unnamed
            }
            found.append("\(position):\(kind)")
        }
        return found.sorted()
    }

    // MARK: Texts

    func testBothLanguagesHaveTheSameTexts() throws {
        let bundles: [(String, Bundle)] = [("interface", L10n.bundle), ("core", NamiConvertError.texts)]
        for (name, bundle) in bundles {
            let en = try table(bundle, "en"), it = try table(bundle, "it")
            XCTAssertEqual(Set(en.keys).subtracting(it.keys), Set<String>(), "\(name): missing in Italian")
            XCTAssertEqual(Set(it.keys).subtracting(en.keys), Set<String>(), "\(name): missing in English")
            for (key, text) in en {
                XCTAssertFalse(text.trimmingCharacters(in: .whitespaces).isEmpty, "\(name) en \(key)")
                guard let other = it[key] else { continue }
                XCTAssertFalse(other.trimmingCharacters(in: .whitespaces).isEmpty, "\(name) it \(key)")
                XCTAssertEqual(placeholders(text), placeholders(other), "\(name) \(key): '\(text)' / '\(other)'")
            }
        }
    }

    func testEveryNameOfTheCatalogHasItsText() throws {
        for language in ["en", "it"] {
            let texts = try table(L10n.bundle, language)
            func check(_ key: String, _ why: String) { XCTAssertNotNil(texts[key], "\(language): no text for \(key) (\(why))") }
            for category in ActionCategory.allCases { check("category.\(category.rawValue)", "category") }
            for kind in ActionKind.allCases {
                check("action.\(kind.rawValue)", "action")
                for spec in kind.paramSpecs {
                    check("param.\(spec.key)", "\(kind)")
                    guard case .choice(let values) = spec.kind else { continue }
                    for value in values where Int(value) == nil && value.count > 1 { check("choice.\(value)", "\(kind).\(spec.key)") }
                }
            }
            for format in OutputFormat.allCases { check("format.\(format.rawValue)", "format") }
        }
        // The texts are found at run time as well, in the language of the system.
        for kind in ActionKind.allCases { XCTAssertNotEqual(L10n.action(kind), "action.\(kind.rawValue)") }
        XCTAssertEqual(L10n.choice("5"), "5 × 5")
        XCTAssertEqual(L10n.choice("24"), "24")
    }

    func testCountsHaveSingularAndPlural() throws {
        for language in ["en", "it"] {
            let texts = try table(L10n.bundle, language)
            for key in ["input.count", "input.ignored"] {
                XCTAssertNotNil(texts["\(key).one"], "\(language) \(key)")
                XCTAssertNotNil(texts["\(key).other"], "\(language) \(key)")
                // In Italian 'file' has one form for both numbers.
                if language == "en" { XCTAssertNotEqual(texts["\(key).one"], texts["\(key).other"], "\(language) \(key)") }
            }
        }
        XCTAssertTrue(L10n.n("input.count", 1).contains("1"))
        XCTAssertTrue(L10n.n("input.count", 12).contains("12"))
    }

    func testEveryErrorHasATextInBothLanguages() throws {
        let core = NamiConvertError.texts
        let keys = ["unreadableImage", "inputNotSupported", "formatNotAvailable", "writeFailed", "renderFailed", "emptyResult",
                    "imageTooLarge", "sideTooLong", "textTooLarge", "missingFile", "invalidProfile", "invalidParameter",
                    "matrixWeights", "outputExists", "unsupportedPresetVersion", "destinationNotSet", "cancelled"]
        for language in ["en", "it"] {
            let texts = try table(core, language)
            for key in keys { XCTAssertNotNil(texts["error.\(key)"], "\(language): error.\(key)") }
            XCTAssertEqual(texts.count, keys.count, "\(language): a text of the core is not used by any error")
        }
        let errors: [NamiConvertError] = [.unreadableImage, .inputNotSupported("ICO"), .formatNotAvailable("AVIF"), .writeFailed, .renderFailed,
                                          .emptyResult, .imageTooLarge, .sideTooLong("WebP", 16_383), .textTooLarge, .missingFile("/a/b.png"),
                                          .invalidProfile("/a/b.icc"), .invalidParameter("x"), .matrixWeights(9), .outputExists, .unsupportedPresetVersion(9),
                                          .destinationNotSet, .cancelled]
        XCTAssertEqual(errors.count, keys.count)
        for error in errors {
            let text = error.localizedDescription
            XCTAssertFalse(text.hasPrefix("error.") || text.contains("%"), "\(error): '\(text)'")
        }
    }

    // MARK: Input

    private func touch(_ url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("x".utf8).write(to: url)
    }

    func testScanReadsFoldersAndCountsWhatItLeavesOut() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NamiConvertTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for name in ["b10.jpg", "b2.jpg", "a.PNG", "notes.txt", "icon.ico", "sub/deep/c.tif", "sub/readme.md", ".hidden.jpg",
                     "Library.photoslibrary/originals/x.jpg", "Some.app/Contents/Resources/y.png"] {
            touch(dir.appendingPathComponent(name))
        }
        let found = ConversionModel.scan([dir])
        // Sorted the way the Finder sorts: 2 before 10.
        XCTAssertEqual(found.images.map { $0.path.replacingOccurrences(of: dir.standardizedFileURL.path + "/", with: "") },
                       ["a.PNG", "b2.jpg", "b10.jpg", "sub/deep/c.tif"])
        // The text file, the Windows icon and the note in the subfolder; packages and hidden files are not counted.
        XCTAssertEqual(found.ignored, 3)
        // Single files: an image, a file of another kind, one that does not exist.
        let single = ConversionModel.scan([dir.appendingPathComponent("b2.jpg"), dir.appendingPathComponent("notes.txt"),
                                           dir.appendingPathComponent("missing.jpg")])
        XCTAssertEqual(single.images.map(\.lastPathComponent), ["b2.jpg"])
        XCTAssertEqual(single.ignored, 2)
        // A package given by name is one item, not a folder to look into.
        let package = ConversionModel.scan([dir.appendingPathComponent("Some.app")])
        XCTAssertEqual([package.images.count, package.ignored], [0, 1])
        XCTAssertEqual(ConversionModel.scan([]).images.count, 0)
    }

    func testFilesAppearAfterTheyAreRead() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NamiConvertTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for name in ["one.jpg", "two.png", "notes.txt"] { touch(dir.appendingPathComponent(name)) }
        let model = ConversionModel(urls: [dir])
        XCTAssertTrue(model.isScanning)
        XCTAssertFalse(model.canStart)
        let done = expectation(description: "the folder is read")
        func poll() {
            if model.isScanning { DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: poll) } else { done.fulfill() }
        }
        poll()
        wait(for: [done], timeout: 10)
        XCTAssertEqual(model.inputs.map(\.url.lastPathComponent), ["one.jpg", "two.png"])
        XCTAssertEqual(model.ignoredCount, 1)
        XCTAssertTrue(model.canStart)
        // The same files again add nothing.
        let again = expectation(description: "added twice")
        model.add([dir]) { again.fulfill() }
        wait(for: [again], timeout: 10)
        XCTAssertEqual(model.inputs.count, 2)
    }

    // MARK: Example of the name

    func testExampleNameFollowsTheFormat() {
        let model = ConversionModel()
        // Without files the example is a photo of a phone.
        model.recipe.output.format = .jpeg
        XCTAssertEqual(model.exampleName, "IMG_0001.jpg")
        model.recipe.output.format = .sameAsSource
        XCTAssertEqual(model.exampleName, "IMG_0001.HEIC")
        model.recipe.output.format = .webp
        model.recipe.output.filenamePattern = "{name}_###"
        model.recipe.output.counterStart = 7
        XCTAssertEqual(model.exampleName, "IMG_0001_007.webp")
        model.recipe.output.letterCase = .allLowercase
        XCTAssertEqual(model.exampleName, "img_0001_007.webp")
        model.recipe.output.filenamePattern = "{}"
        XCTAssertEqual(model.exampleName, "{}.webp")
    }
}
