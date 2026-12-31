import XCTest
import AppKit
import CoreGraphics
import ImageIO
import SwiftUI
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
            for group in ActionGroup.allCases { check("group.\(group.rawValue)", "group") }
            for policy in ColorProfilePolicy.allCases { check("profile.\(policy.rawValue)", "color profile") }
            for intent in RenderingIntent.allCases { check("choice.\(intent.rawValue)", "rendering intent") }
            for key in anchorKeys { check("choice.\(key)", "position") }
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

    /// What the chain is made of is a module, in every text and in both languages.
    func testTheTextsSpeakOfModules() throws {
        for (name, bundle) in [("interface", L10n.bundle), ("core", NamiConvertError.texts)] {
            for language in ["en", "it"] {
                for (key, text) in try table(bundle, language) {
                    XCTAssertNil(text.range(of: "\\b(azion[ei]|actions?)\\b", options: [.regularExpression, .caseInsensitive]), "\(name) \(language) \(key): \(text)")
                }
            }
        }
        let it = try table(L10n.bundle, "it"), en = try table(L10n.bundle, "en")
        func names(_ texts: [String: String], _ group: ActionGroup) -> [String] {
            group.actions { texts["action.\($0.rawValue)"] ?? "" }.map { texts["action.\($0.rawValue)"] ?? "" }
        }
        // The one group with an order of its own.
        XCTAssertEqual(names(it, .metadata), ["Modifica di IPTC e XMP", "Risoluzione in stampa", "Spostamento data EXIF",
                                              "Profilo colore: assegnazione", "Profilo colore: conversione"])
        XCTAssertEqual(names(en, .metadata), ["IPTC and XMP editing", "Print resolution", "EXIF date shift", "Color profile: assignment", "Color profile: conversion"])
        for (language, texts) in [("en", en), ("it", it)] {
            for group in [ActionGroup.geometry, .adjustments, .filters] {
                let list = names(texts, group)
                XCTAssertEqual(list, list.sorted { $0.compare($1, options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: language)) == .orderedAscending },
                               "\(language) \(group)")
            }
        }
        XCTAssertTrue(names(it, .geometry).contains("Rimozione margini"))
        // The watermark has a place of its own; the text stays in the chain.
        XCTAssertFalse(ActionGroup.allCases.contains { $0.actions(name: { $0.rawValue }).contains(.watermark) })
        XCTAssertTrue(names(it, .filters).contains("Testo"))
        XCTAssertEqual([it["group.metadata"], it["group.metadataShort"]], ["Metadati e colore", "Metadati"])
        XCTAssertEqual([en["group.metadata"], en["group.metadataShort"]], ["Metadata and color", "Metadata"])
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
                    "imageTooLarge", "sideTooLong", "tooManyPixels", "textTooLarge", "missingFile", "noFile.watermark", "noFile.mask", "invalidProfile", "invalidParameter",
                    "matrixWeights", "outputExists", "unsupportedPresetVersion", "destinationNotSet", "cancelled"]
        for language in ["en", "it"] {
            let texts = try table(core, language)
            for key in keys { XCTAssertNotNil(texts["error.\(key)"], "\(language): error.\(key)") }
            XCTAssertEqual(texts.count, keys.count, "\(language): a text of the core is not used by any error")
        }
        let errors: [NamiConvertError] = [.unreadableImage, .inputNotSupported("ICO"), .formatNotAvailable("AVIF"), .writeFailed, .renderFailed,
                                          .emptyResult, .imageTooLarge, .sideTooLong("WebP", 16_383), .tooManyPixels("HEIC (libheif)", 142),
                                          .textTooLarge, .missingFile("/a/b.png"), .noFileChosen(.watermark), .noFileChosen(.mask),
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

    func testAStoppedScanAddsNothing() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NamiConvertTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for name in ["one.jpg", "two.png"] { touch(dir.appendingPathComponent(name)) }
        let model = ConversionModel()
        let stopped = expectation(description: "stopped")
        model.add([dir]) { stopped.fulfill() }
        model.stopScan()
        wait(for: [stopped], timeout: 10)
        XCTAssertFalse(model.isScanning)
        XCTAssertEqual(model.inputs.count, 0)
        // The list takes files again.
        let again = expectation(description: "again")
        model.add([dir]) { again.fulfill() }
        wait(for: [again], timeout: 10)
        XCTAssertEqual(model.inputs.count, 2)
        // With the format of the originals, the settings shown are the ones of the formats in the list.
        XCTAssertEqual(model.formatsOfInputs, [.jpeg, .png])
    }

    func testDrawingsAreTakenLikeImages() throws {
        let dir = temporaryFolder()
        for name in ["a.svg", "b.SVGZ", "c.ai", "d.jpg", "e.pdf", "f.eps"] { touch(dir.appendingPathComponent(name)) }
        let found = ConversionModel.scan([dir])
        XCTAssertEqual(found.images.map(\.lastPathComponent), ["a.svg", "b.SVGZ", "c.ai", "d.jpg"])
        XCTAssertEqual(found.ignored, 2)
        let model = ConversionModel(store: temporaryStore().store)
        let added = expectation(description: "added")
        model.add([dir.appendingPathComponent("c.ai"), dir.appendingPathComponent("b.SVGZ")]) { added.fulfill() }
        wait(for: [added], timeout: 10)
        XCTAssertEqual(model.inputs.count, 2)
        // A drawing is converted as a PNG when the files keep the format of their originals.
        model.recipe.output.format = .sameAsSource
        XCTAssertEqual(model.formatsOfInputs, [.png])
        XCTAssertEqual(model.exampleName, "c.png")
    }

    // MARK: Numbers written by hand

    func testANumberIsReadTheWayItIsWritten() {
        let it = Locale(identifier: "it_IT"), en = Locale(identifier: "en_US")
        func read(_ text: String, _ locale: Locale, _ range: ClosedRange<Double> = 0...99_999, integer: Bool = false) -> Double? {
            NumberField.number(text, in: range, integer: integer, locale: locale)
        }
        XCTAssertEqual(read("800", it), 800)
        XCTAssertEqual(read("0,5", it), 0.5)
        XCTAssertEqual(read("0.5", it), 0.5)
        XCTAssertEqual(read("2.5", it), 2.5)
        XCTAssertEqual(read("1.920", it), 1_920)
        XCTAssertEqual(read("1.920,5", it), 1_920.5)
        XCTAssertEqual(read("1,920", en), 1_920)
        XCTAssertEqual(read("0,5", en), 0.5)
        XCTAssertEqual(read(" 12 000 ", it), 12_000)
        XCTAssertEqual(read("-30", it, -100...100), -30)
        XCTAssertEqual(read("500", it, 0...100), 100)
        XCTAssertEqual(read("2,6", it, integer: true), 3)
        for text in ["", "-", "abc", "1,2,3", "nan", "inf"] { XCTAssertNil(read(text, it), text) }
        // What the field shows is read back as the same number.
        for value in [0, 0.125, 72, 1_920, 99_999] {
            for locale in [it, en] { XCTAssertEqual(read(NumberField.text(value, integer: false, locale: locale), locale), value) }
        }
    }

    // MARK: Example of the name

    func testExampleNameUsesTheContentOfTheFirstFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NamiConvertTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("photo.png")
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try XCTUnwrap(ctx.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        let model = ConversionModel()
        let added = expectation(description: "added")
        model.add([url]) { added.fulfill() }
        wait(for: [added], timeout: 10)
        model.recipe.output.format = .jpeg
        model.recipe.output.filenamePattern = "{name}_{width}x{height}"
        let read = expectation(description: "read")
        func poll() {
            if model.exampleName == "photo_40x30.jpg" { read.fulfill() } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: poll) }
        }
        poll()
        wait(for: [read], timeout: 10)
    }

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

    // MARK: Settings and profiles

    /// A store of its own: its settings and its profiles are thrown away with the test.
    private func temporaryStore(_ name: String = UUID().uuidString) -> (store: ConverterStore, defaults: UserDefaults, dir: URL) {
        let place = FileManager.default.temporaryDirectory.appendingPathComponent("NamiConvertTests-\(name)", isDirectory: true)
        // Preferences named by a path are in that place, not among the ones of the person.
        let suite = place.appendingPathComponent("preferences").path
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let dir = place.appendingPathComponent("profiles", isDirectory: true)
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: place)
        }
        return (ConverterStore(defaults: defaults, directory: dir), defaults, dir)
    }

    /// Waits until something that is worked out away from the main thread is there.
    private func waitUntil(_ what: String, timeout: TimeInterval = 10, _ condition: @escaping () -> Bool) {
        let done = expectation(description: what)
        func poll() {
            if condition() { done.fulfill() } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: poll) }
        }
        poll()
        wait(for: [done], timeout: timeout)
    }

    private func picture(_ url: URL, width: Int = 40, height: Int = 30) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let ctx = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try XCTUnwrap(ctx.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
    }

    func testTheStoreKeepsTheGeneralSettingsAndTheProfileChosen() throws {
        let first = temporaryStore("keeps")
        // The profiles of the module are always there, and can't be deleted.
        XCTAssertEqual(first.store.profiles.map(\.id), [ConverterStore.defaultProfileID, "builtin:web"])
        XCTAssertEqual(first.store.selectedProfileID, ConverterStore.defaultProfileID)
        XCTAssertThrowsError(try first.store.delete("builtin:web"))
        XCTAssertTrue(first.store.profiles.allSatisfy { !$0.name.isEmpty && !$0.name.hasPrefix("profiles.") })
        first.store.general.keepFileDates = true
        first.store.general.autoOrient = false
        var r = Recipe()
        r.output.format = .webp
        // A new profile is the one chosen.
        let added = try first.store.add(r, named: "Mine")
        XCTAssertEqual(first.store.selectedProfileID, added.id)
        XCTAssertEqual(first.store.userProfiles.map(\.name), ["Mine"])
        // Another store on the same defaults and folder: the next run of the app.
        let second = ConverterStore(defaults: first.defaults, directory: first.dir)
        XCTAssertEqual(second.general, first.store.general)
        XCTAssertEqual(second.selectedProfileID, added.id)
        XCTAssertEqual(second.selectedProfile.recipe.output.format, .webp)
        // Renamed, it stays the one chosen; deleted, the choice goes back to the first of the module.
        try second.rename(added.id, to: "Yours")
        XCTAssertEqual(second.selectedProfile.name, "Yours")
        try second.delete(second.selectedProfileID)
        XCTAssertEqual(second.selectedProfileID, ConverterStore.defaultProfileID)
        XCTAssertEqual(second.profiles.count, 2)
    }

    func testTheSettingsFileOfTheAppTakesTheSettingsAndTheProfiles() throws {
        let source = temporaryStore("payload-source").store
        source.general.keepAnimation = false
        source.showsDestination = false
        source.general.flattenColor = RGBAColor(red: 0.2, green: 0.4, blue: 0.6)
        var r = Recipe(actions: [ActionStep(.invert)])
        r.output.format = .tiff
        r.output.folderPath = NSHomeDirectory() + "/Pictures/Out"
        try source.add(r, named: "Print")
        let payload = source.exportPayload()
        // Only what makes sense on another Mac: no last recipe, no profile chosen.
        XCTAssertEqual(Set(payload.keys), ["general", "profiles", "showsDestination"])
        XCTAssertTrue(JSONSerialization.isValidJSONObject(payload))
        let text = String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self)
        XCTAssertFalse(text.contains(NSHomeDirectory()), "a path of this Mac is in the settings file")
        // Through a file and into another store.
        let read = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        let target = temporaryStore("payload-target").store
        target.applyPayload(read)
        XCTAssertEqual(target.general, source.general)
        XCTAssertFalse(target.showsDestination)
        XCTAssertEqual(target.userProfiles.map(\.name), ["Print"])
        XCTAssertTrue(target.userProfiles[0].recipe.isSameProfile(as: r))
        XCTAssertEqual(target.selectedProfileID, ConverterStore.defaultProfileID)
        // A file without the converter, or with something else in its place, changes nothing.
        target.applyPayload([:])
        target.applyPayload(["general": "x", "profiles": 3])
        XCTAssertEqual(target.general, source.general)
        XCTAssertEqual(target.userProfiles.count, 1)
    }

    func testAProfileGivesItsParametersToTheWindow() throws {
        let store = temporaryStore("window").store
        let model = ConversionModel(store: store)
        XCTAssertFalse(model.isProfileModified)
        model.selectProfile("builtin:web")
        XCTAssertEqual(store.selectedProfileID, "builtin:web")
        XCTAssertEqual(model.recipe.output.format, .jpeg)
        XCTAssertTrue(model.recipe.resize.isEnabled)
        XCTAssertFalse(model.isProfileModified)
        model.recipe.output.format = .png
        XCTAssertTrue(model.isProfileModified)
        // Chosen again, the profile takes the place of the changes.
        model.selectProfile("builtin:web")
        XCTAssertFalse(model.isProfileModified)
        // The general settings are not part of a profile: they go into what the converter gets.
        store.general.keepFileDates = true
        XCTAssertFalse(model.isProfileModified)
        XCTAssertFalse(model.recipe.output.keepFileDates)
        XCTAssertTrue(model.effectiveRecipe.output.keepFileDates)
        XCTAssertEqual(model.effectiveRecipe.output.format, .jpeg)
        model.selectProfile("nope")
        XCTAssertEqual(store.selectedProfileID, "builtin:web")
    }

    func testTheSettingsOpenInTheAppWhenItHasAPlaceForThem() {
        let model = ConversionModel(store: temporaryStore().store)
        model.openSettings()
        XCTAssertTrue(model.showsSettings)
        model.showsSettings = false
        var opened = 0
        model.onOpenSettings = { opened += 1 }
        model.openSettings()
        XCTAssertEqual(opened, 1)
        XCTAssertFalse(model.showsSettings)
    }

    // MARK: List

    func testTheListShowsTheOriginalsOrTheFilesToCome() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NamiConvertTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let short = dir.appendingPathComponent("in/a.png")
        try picture(short)
        let out = dir.appendingPathComponent("out", isDirectory: true)
        let model = ConversionModel(store: temporaryStore().store)
        model.recipe.output.format = .jpeg
        model.recipe.output.destination = .folder
        model.recipe.output.folderPath = out.path
        model.recipe.output.filenamePattern = "{name}_web"
        let added = expectation(description: "added")
        model.add([short]) { added.fulfill() }
        wait(for: [added], timeout: 10)
        let item = try XCTUnwrap(model.inputs.first)
        model.tab = .origin
        XCTAssertEqual(model.row(item).name, "a.png")
        XCTAssertEqual(model.row(item).folder, ConversionModel.shortPath(short.deletingLastPathComponent()))
        // The other tab: the file the conversion will write, known before the work.
        model.tab = .destination
        waitUntil("the names are planned") { model.row(item).name == "a_web.jpg" }
        XCTAssertEqual(model.row(item).folder, ConversionModel.shortPath(out))
        // The name follows the parameters.
        model.recipe.output.format = .webp
        waitUntil("the names follow the format") { model.row(item).name == "a_web.webp" }
        // The first file of a new list is the one selected, and the one in the picture.
        XCTAssertEqual(model.selectedInputs, [short.standardizedFileURL])
        XCTAssertEqual(model.previewURL, short.standardizedFileURL)
        waitUntil("the picture is made") { model.preview.image != nil && model.preview.url == short.standardizedFileURL }
        XCTAssertEqual(model.preview.pixelSize, CGSize(width: 40, height: 30))
        // A column is as wide as its longest text, and follows the files that are added.
        let narrow = model.widths
        let long = dir.appendingPathComponent("in/" + String(repeating: "a very long name ", count: 6) + ".png")
        try picture(long)
        model.tab = .origin
        let more = expectation(description: "more")
        model.add([long]) { more.fulfill() }
        wait(for: [more], timeout: 10)
        waitUntil("the columns follow the list") { model.widths.name > narrow.name + 200 }
        model.chooseInputs([long.standardizedFileURL])
        XCTAssertEqual(model.previewURL, long.standardizedFileURL)
        model.removeAllInputs()
        waitUntil("the columns go back") { model.widths.name < narrow.name + 50 }
        XCTAssertNil(model.previewURL)
    }

    func testABatchShowsTheDestinationAndTheProgressOfEachFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NamiConvertTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for name in ["one", "two"] { try picture(dir.appendingPathComponent("in/\(name).png")) }
        let then = Date(timeIntervalSince1970: 1_000_000_000)
        try FileManager.default.setAttributes([.modificationDate: then], ofItemAtPath: dir.appendingPathComponent("in/one.png").path)
        let store = temporaryStore().store
        // A general setting reaches the batch through the recipe the converter gets.
        store.general.keepFileDates = true
        let model = ConversionModel(store: store)
        model.recipe.output.format = .jpeg
        model.recipe.output.folderPath = dir.appendingPathComponent("out").path
        var opened: [URL] = []
        model.openFolder = { opened.append($0) }
        let added = expectation(description: "added")
        model.add([dir.appendingPathComponent("in")]) { added.fulfill() }
        wait(for: [added], timeout: 10)
        // The options are the first thing the window shows.
        XCTAssertEqual(model.tab, .options)
        model.start(askingConflicts: false)
        XCTAssertEqual(model.tab, .destination)
        XCTAssertTrue(model.isRunning)
        waitUntil("the batch ends", timeout: 60) { model.summary != nil }
        XCTAssertEqual(model.summary?.converted, 2)
        XCTAssertEqual(model.inputs.map(\.status), [.done, .done])
        XCTAssertEqual(model.inputs.map(\.progress), [1, 1])
        XCTAssertTrue(model.convertedWholeList)
        // The list shows the files written, and the Finder their folder.
        XCTAssertEqual(model.inputs.map { model.row($0).name }, ["one.jpg", "two.jpg"])
        XCTAssertEqual(opened.map(\.lastPathComponent), ["out"])
        XCTAssertEqual(model.fileToReveal(of: model.inputs[0].url)?.lastPathComponent, "one.jpg")
        let written = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent("out/one.jpg").path)[.modificationDate] as? Date)
        XCTAssertEqual(written.timeIntervalSince1970, then.timeIntervalSince1970, accuracy: 1)
    }

    // MARK: A part of the list

    /// A list of pictures, read by a model that opens no folder.
    private func model(_ names: [String], in dir: URL, size: CGSize = CGSize(width: 40, height: 30),
                       converter: NamiConverter = NamiConverter()) throws -> ConversionModel {
        for name in names { try picture(dir.appendingPathComponent("in/\(name).png"), width: Int(size.width), height: Int(size.height)) }
        let model = ConversionModel(converter: converter, store: temporaryStore().store)
        model.openFolder = { _ in }
        model.recipe.output.format = .jpeg
        model.recipe.output.folderPath = dir.appendingPathComponent("out").path
        let added = expectation(description: "added")
        model.add([dir.appendingPathComponent("in")]) { added.fulfill() }
        wait(for: [added], timeout: 10)
        XCTAssertEqual(model.inputs.count, names.count)
        return model
    }

    private func temporaryFolder() -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NamiConvertTests-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func written(_ dir: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("out").path)) ?? []).sorted()
    }

    func testTheSelectionIsConvertedWithTheNamesOfTheWholeList() throws {
        let dir = temporaryFolder()
        let model = try self.model(["a", "b", "c"], in: dir)
        model.recipe.output.filenamePattern = "{name}_##"
        let urls = model.inputs.map(\.url)
        XCTAssertEqual(model.filesToConvert, urls)
        model.scope = .selection
        model.chooseInputs([urls[2], urls[1]])
        XCTAssertEqual(model.filesToConvert, [urls[1], urls[2]])
        model.start(askingConflicts: false)
        XCTAssertEqual(model.total, 2)
        waitUntil("the selection ends", timeout: 60) { model.summary != nil }
        // The second and the third file keep the numbers they have in the list.
        XCTAssertEqual(written(dir), ["b_02.jpg", "c_03.jpg"])
        XCTAssertEqual(model.inputs.map(\.status), [.waiting, .done, .done])
        XCTAssertFalse(model.convertedWholeList)
        // With no file selected there is nothing to convert.
        model.chooseInputs([])
        XCTAssertFalse(model.canStart)
        model.scope = .all
        XCTAssertTrue(model.canStart)
    }

    func testOneFileIsConvertedWhateverIsSelected() throws {
        let dir = temporaryFolder()
        let model = try self.model(["a", "b"], in: dir)
        let urls = model.inputs.map(\.url)
        model.chooseInputs([urls[0]])
        XCTAssertFalse(model.canConvert(only: dir.appendingPathComponent("in/z.png")))
        XCTAssertNil({ model.tab = .destination; return model.fileToReveal(of: urls[1]) }())
        model.convert(only: urls[1])
        waitUntil("the file ends", timeout: 60) { model.summary != nil }
        XCTAssertEqual(written(dir), ["b.jpg"])
        XCTAssertEqual(model.inputs.map(\.status), [.waiting, .done])
        XCTAssertEqual(model.fileToReveal(of: urls[1])?.lastPathComponent, "b.jpg")
        model.tab = .origin
        XCTAssertEqual(model.fileToReveal(of: urls[1]), urls[1])
    }

    func testTheFolderOfTheResultsIsTheOneThatHoldsThemAll() {
        let home = URL(fileURLWithPath: "/Users/me", isDirectory: true)
        func folder(_ paths: String...) -> String? {
            ConversionModel.folderToShow(paths.map { URL(fileURLWithPath: $0, isDirectory: true) }, home: home)?.path
        }
        XCTAssertNil(folder())
        XCTAssertEqual(folder("/Users/me/Pictures/out"), "/Users/me/Pictures/out")
        XCTAssertEqual(folder("/Users/me/Pictures/out/a", "/Users/me/Pictures/out/b"), "/Users/me/Pictures/out")
        // Two places with nothing in common but the home or the disk: the first one.
        XCTAssertEqual(folder("/Users/me/Pictures/a", "/Users/me/Desktop/b"), "/Users/me/Pictures/a")
        XCTAssertEqual(folder("/Volumes/One/a", "/Volumes/Two/b"), "/Volumes/One/a")
        XCTAssertEqual(folder("/Volumes/One/a", "/Volumes/One/b"), "/Volumes/One/a")
        XCTAssertEqual(folder("/Volumes/One", "/Volumes/One"), "/Volumes/One")
    }

    // MARK: Picture

    func testThePictureIsTheResultUnlessAnOriginalIsClicked() throws {
        let dir = temporaryFolder()
        let model = try self.model(["a", "b"], in: dir)
        let urls = model.inputs.map(\.url)
        model.recipe.resize = ActionStep(.resize, params: ["mode": .text("width"), "unit": .text("percent"), "width": .number(50)])
        func isShown(_ original: Bool, _ size: CGSize, _ url: URL) -> Bool {
            model.preview.image != nil && !model.preview.isLoading && model.preview.isOriginal == original && model.preview.pixelSize == size && model.preview.url == url
        }
        let whole = CGSize(width: 40, height: 30), half = CGSize(width: 20, height: 15)
        waitUntil("the result") { isShown(false, half, urls[0]) }
        // A click in the options or in the Destination list leaves the result.
        model.tab = .destination
        model.chooseInputs([urls[1]])
        waitUntil("the result of another file") { isShown(false, half, urls[1]) }
        // A click in the Source list shows the original.
        model.tab = .origin
        XCTAssertFalse(model.previewsOriginal)
        model.chooseInputs([urls[1]])
        waitUntil("the original") { isShown(true, whole, urls[1]) }
        // A parameter changed brings the result back, and so do an action added and another tab.
        model.recipe.resize.params["width"] = .number(25)
        waitUntil("the result again") { model.preview.isOriginal == false && model.preview.pixelSize?.width == 10 }
        model.chooseInputs([urls[0]])
        XCTAssertTrue(model.previewsOriginal)
        model.addAction(.invert)
        XCTAssertFalse(model.previewsOriginal)
        model.chooseInputs([urls[0]])
        XCTAssertTrue(model.previewsOriginal)
        model.tab = .options
        XCTAssertFalse(model.previewsOriginal)
        // Nothing selected, nothing shown: no picture and no message.
        model.chooseInputs([])
        waitUntil("nothing") { model.preview.url == nil && model.preview.image == nil }
        XCTAssertNil(model.preview.message)
    }

    func testThePictureHasThePixelsItIsShownWith() {
        XCTAssertEqual(ConversionModel.previewSide(shown: 0), 1_600)
        XCTAssertEqual(ConversionModel.previewSide(shown: 1_600), 1_600)
        XCTAssertEqual(ConversionModel.previewSide(shown: 1_601), 3_200)
        XCTAssertNil(ConversionModel.previewSide(shown: 3_201))
    }

    func testTheZoomKeepsThePictureInItsArea() {
        // 1000 x 500 pixels in 420 x 420 points of a Retina screen: 400 points of room, 800 pixels.
        let g = PictureGeometry(picture: CGSize(width: 1_000, height: 500), area: CGSize(width: 420, height: 420), backing: 2)
        XCTAssertEqual(g.fit, 0.8, accuracy: 0.001)
        XCTAssertEqual(g.frame(zoom: g.fit, center: CGPoint(x: 0.5, y: 0.5)), CGRect(x: 10, y: 110, width: 400, height: 200))
        XCTAssertEqual(g.clamped(9), 4)
        XCTAssertEqual(g.clamped(0.01), g.fit, accuracy: 0.001)
        // Dragged beyond its side the picture stops there: no empty strip.
        let corner = g.frame(zoom: 4, center: CGPoint(x: 0, y: 0))
        XCTAssertEqual(corner.origin, .zero)
        XCTAssertEqual(corner.size, CGSize(width: 2_000, height: 1_000))
        XCTAssertEqual(g.frame(zoom: 4, center: CGPoint(x: 1, y: 1)).maxX, 420, accuracy: 0.001)
        // The point under the pointer stays where it is.
        let point = CGPoint(x: 250, y: 200), center = CGPoint(x: 0.5, y: 0.5)
        let before = g.frame(zoom: 2, center: center)
        let after = g.frame(zoom: 4, center: g.center(center, from: 2, to: 4, keeping: point))
        XCTAssertEqual((point.x - before.minX) / before.width, (point.x - after.minX) / after.width, accuracy: 0.001)
        XCTAssertEqual((point.y - before.minY) / before.height, (point.y - after.minY) / after.height, accuracy: 0.001)
        // The buttons go through the choices of the menu, from the whole picture to 400%.
        XCTAssertEqual(g.step(from: 0.8, up: true), 1)
        XCTAssertEqual(g.step(from: 1, up: true), 2)
        XCTAssertEqual(g.step(from: 4, up: true), 4)
        XCTAssertEqual(g.step(from: 1, up: false), 0.8, accuracy: 0.001)
        // A picture smaller than its area can be seen at its real size; an empty area breaks nothing.
        let small = PictureGeometry(picture: CGSize(width: 40, height: 30), area: CGSize(width: 420, height: 420), backing: 2)
        XCTAssertEqual([small.fit, small.minZoom], [4, 1])
        let none = PictureGeometry(picture: .zero, area: .zero, backing: 2)
        XCTAssertEqual(none.frame(zoom: 1, center: center).size, .zero)
    }

    func testOnlyAPictureWithHolesShowsTheGround() throws {
        func image(_ info: CGImageAlphaInfo, _ draw: (CGContext) -> Void) throws -> CGImage {
            let ctx = try XCTUnwrap(CGContext(data: nil, width: 64, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info.rawValue))
            draw(ctx)
            return try XCTUnwrap(ctx.makeImage())
        }
        let whole = CGRect(x: 0, y: 0, width: 64, height: 48)
        let paint: (CGContext) -> Void = { $0.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); $0.fill(whole) }
        XCTAssertFalse(try image(.noneSkipLast, paint).showsGround)
        // An alpha channel that is full everywhere hides the ground all the same.
        XCTAssertFalse(try image(.premultipliedLast, paint).showsGround)
        XCTAssertTrue(try image(.premultipliedLast) { ctx in paint(ctx); ctx.clear(CGRect(x: 20, y: 10, width: 24, height: 20)) }.showsGround)
    }

    /// A reduced copy of an opaque picture has no transparent rim: the checkerboard would show for it.
    func testAReducedOpaquePictureHidesTheGround() throws {
        let dir = temporaryFolder()
        let url = dir.appendingPathComponent("wide.png")
        try picture(url, width: 2_501, height: 1_333)
        let converter = NamiConverter()
        XCTAssertFalse(try converter.originalPreview(of: url, maxSide: 1_600).image.showsGround)
        XCTAssertFalse(try converter.resultPreview(of: url, recipe: Recipe(), index: 0, maxSide: 1_600).image.showsGround)
    }

    /// The size the picture has with this width of the resize.
    private func shows(_ width: Int, in model: ConversionModel) -> Bool {
        model.preview.image != nil && !model.preview.isLoading && model.preview.pixelSize?.width == CGFloat(width)
    }

    private func resizeTo(_ width: Int) -> ActionStep { ActionStep(.resize, params: ["mode": .text("width"), "width": .number(Double(width))]) }

    /// Convert pressed right after a change: the picture is the one of the new value, with the batch still running.
    func testThePictureFollowsAValueChangedRightBeforeTheConversion() throws {
        let dir = temporaryFolder()
        // The batch goes on until its drawing is let through.
        let gate = DispatchSemaphore(value: 0)
        let model = try self.model(["a", "b"], in: dir, converter: NamiConverter(options: .init(vectorRasterizer: { _, _ in gate.wait(); return nil })))
        let drawing = dir.appendingPathComponent("drawing.svg"), added = expectation(description: "added")
        try Data("<svg/>".utf8).write(to: drawing)
        model.add([drawing]) { added.fulfill() }
        wait(for: [added], timeout: 10)
        waitUntil("the first picture") { self.shows(40, in: model) }

        model.recipe.resize = resizeTo(20)
        model.start(askingConflicts: false)
        waitUntil("the picture of the new value") { self.shows(20, in: model) }
        // Another file can be looked at, and a value can change again.
        model.chooseInputs([model.inputs[1].url])
        waitUntil("the picture of another file") { model.preview.url == model.inputs[1].url && self.shows(20, in: model) }
        model.recipe.resize = resizeTo(10)
        waitUntil("the picture of a value changed meanwhile") { self.shows(10, in: model) }
        XCTAssertTrue(model.isRunning)

        gate.signal()
        waitUntil("the batch ends", timeout: 60) { model.summary != nil }
        XCTAssertEqual(model.summary?.converted, 2)
        XCTAssertEqual(model.summary?.failed, 1)
        XCTAssertTrue(shows(10, in: model))
    }

    /// A value that moves without a pause leaves the picture of its last position.
    func testThePictureIsTheOneOfTheLastValue() throws {
        let dir = temporaryFolder()
        let model = try self.model(["a"], in: dir, size: CGSize(width: 1_200, height: 900))
        waitUntil("the first picture") { self.shows(1_200, in: model) }
        for last in [400, 1_200] {
            for step in 0..<25 {
                model.recipe.resize = resizeTo(500 + step * 10)
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            }
            // Also when it goes back to where it started from.
            model.recipe.resize = resizeTo(last)
            waitUntil("the last value") { self.shows(last, in: model) }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.4))
            XCTAssertTrue(shows(last, in: model))
        }
        // The window that closes lets the originals go, and what it asked for does not come back.
        model.recipe.resize = resizeTo(300)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        model.releasePictures()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
        XCTAssertFalse(model.preview.isLoading)
    }

    /// A ground as an app gives it, which keeps what it is told.
    private final class Ground: NSView, PreviewGround {
        var shown: [(image: CGImage?, frame: CGRect)] = []
        func show(_ image: CGImage?, in frame: CGRect) { shown.append((image, frame)) }
    }

    private func transparentPicture(width: Int = 100, height: Int = 50) throws -> CGImage {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        return try XCTUnwrap(ctx.makeImage())
    }

    func testTheGroundOfTheAppFollowsThePicture() throws {
        let ground = Ground(), image = try transparentPicture()
        let view = PictureView.Backed(ground: ground)
        view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
        // Behind the picture, as large as its whole area.
        XCTAssertEqual(view.subviews.map { $0 === ground }, [true, false])
        XCTAssertEqual(ground.frame, view.bounds)
        XCTAssertEqual(view.area.frame, view.bounds)
        /// The place the ground was told last is the one of the picture, from the bottom left.
        func check(_ zoom: CGFloat?, center: CGPoint = CGPoint(x: 0.5, y: 0.5), line: UInt = #line) throws {
            let told = try XCTUnwrap(ground.shown.last, line: line)
            let g = PictureGeometry(picture: CGSize(width: 1_000, height: 500), area: view.bounds.size, backing: NSScreen.main?.backingScaleFactor ?? 2)
            let frame = g.frame(zoom: zoom ?? g.fit, center: center)
            XCTAssertTrue(told.image === image, line: line)
            XCTAssertEqual(told.frame.minX, frame.minX, accuracy: 0.01, line: line)
            XCTAssertEqual(told.frame.minY, view.bounds.height - frame.maxY, accuracy: 0.01, line: line)
            XCTAssertEqual(told.frame.width, frame.width, accuracy: 0.01, line: line)
            XCTAssertEqual(told.frame.height, frame.height, accuracy: 0.01, line: line)
        }
        func show(zoom: CGFloat?) { view.area.show(image, source: nil, pixelSize: CGSize(width: 1_000, height: 500), isTransparent: true, zoom: zoom) }
        show(zoom: nil)
        try check(nil)
        // The same picture again is not told again.
        var count = ground.shown.count
        show(zoom: nil)
        XCTAssertEqual(ground.shown.count, count)
        // Larger, and with the area of another size.
        show(zoom: 4)
        XCTAssertGreaterThan(ground.shown.count, count)
        try check(4)
        count = ground.shown.count
        view.setFrameSize(NSSize(width: 500, height: 260))
        XCTAssertGreaterThan(ground.shown.count, count)
        XCTAssertEqual(ground.frame, view.bounds)
        try check(4)
        // Moved with two fingers: down and to the right, by points.
        let scroll = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 30, wheel2: 40, wheel3: 0).flatMap(NSEvent.init(cgEvent:)))
        XCTAssertTrue(scroll.hasPreciseScrollingDeltas)
        let start = try XCTUnwrap(ground.shown.last).frame
        view.area.scrollWheel(with: scroll)
        let end = try XCTUnwrap(ground.shown.last).frame
        XCTAssertEqual(end.minX - start.minX, scroll.scrollingDeltaX, accuracy: 0.01)
        XCTAssertEqual(end.minY - start.minY, -scroll.scrollingDeltaY, accuracy: 0.01)
        XCTAssertEqual(end.size, start.size)
        // The picture goes away, and its ground with it.
        PictureView.dismantleNSView(view, coordinator: ())
        XCTAssertNil(try XCTUnwrap(ground.shown.last).image)
    }

    /// The color in the middle of the transparent half of the picture.
    private func groundColor(of view: NSView) throws -> NSColor {
        let copy = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: copy)
        return try XCTUnwrap(copy.colorAt(x: copy.pixelsWide * 3 / 4, y: copy.pixelsHigh / 2)?.usingColorSpace(.deviceRGB))
    }

    func testWithoutAGroundOfTheAppThePictureHasItsSquares() throws {
        let image = try transparentPicture()
        func area(_ ground: PreviewGround?, isTransparent: Bool = true) -> NSView {
            let view = PictureView.Backed(ground: ground)
            view.frame = NSRect(x: 0, y: 0, width: 220, height: 120)
            view.area.show(image, source: nil, pixelSize: CGSize(width: 100, height: 50), isTransparent: isTransparent, zoom: nil)
            return view.area
        }
        let squares = try groundColor(of: area(nil))
        XCTAssertEqual(squares.alphaComponent, 1, accuracy: 0.01)
        XCTAssertGreaterThan(squares.redComponent, 0.7)
        // The ground of the app is a view behind: over it the picture draws nothing of its own.
        XCTAssertEqual(try groundColor(of: area(Ground())).alphaComponent, 0, accuracy: 0.01)
        XCTAssertEqual(try groundColor(of: area(nil, isTransparent: false)).alphaComponent, 0, accuracy: 0.01)
        // The window asks the app for it when it makes the picture.
        var made: [Ground] = []
        ConverterLooks.makeGround = { let next = Ground(); made.append(next); return next }
        defer { ConverterLooks.makeGround = nil }
        let host = NSHostingView(rootView: PictureView(image: image, source: nil, pixelSize: CGSize(width: 100, height: 50), isTransparent: true,
                                                       zoom: .constant(nil), label: "picture"))
        host.frame = NSRect(x: 0, y: 0, width: 220, height: 120)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(made.count, 1)
        XCTAssertTrue(made.first?.shown.last?.image === image)
    }

    // MARK: Actions

    func testSeveralActionsAreRemovedTogether() {
        let model = ConversionModel(store: temporaryStore().store)
        model.recipe.actionsEnabled = false
        for kind in [ActionKind.addBorder, .invert, .sharpen, .text] { model.addAction(kind) }
        // An action is added to be applied, and it is the one whose values are shown.
        XCTAssertTrue(model.recipe.actionsEnabled)
        XCTAssertEqual(model.selectedStep, model.recipe.actions.last?.id)
        // The text stays last.
        model.addAction(.rotate)
        XCTAssertEqual(model.recipe.actions.map(\.kind), [.addBorder, .invert, .sharpen, .rotate, .text])
        let ids = model.recipe.actions.map(\.id)
        model.selectSteps([ids[1], ids[3]])
        // With more than one there are no values to show, and nothing to move.
        XCTAssertNil(model.selectedStep)
        XCTAssertFalse(model.canMoveSelectedAction(by: 1))
        model.removeSelectedActions()
        XCTAssertEqual(model.recipe.actions.map(\.kind), [.addBorder, .sharpen, .text])
        XCTAssertEqual(model.selectedStep, ids[2])
        model.selectSteps(Set(ids))
        model.removeSelectedActions()
        XCTAssertTrue(model.recipe.actions.isEmpty)
        XCTAssertNil(model.selectedStep)
    }

    /// The window opens with the text that says what the actions do, whatever the recipe holds.
    func testNoActionIsSelectedUntilOneIsChosen() throws {
        let store = temporaryStore().store
        let recipe = Recipe(actions: [ActionStep(.exposure), ActionStep(.addBorder)])
        let model = ConversionModel(recipe: recipe, store: store)
        XCTAssertNil(model.selectedStep)
        XCTAssertTrue(model.selectedSteps.isEmpty)
        // Nothing to move and nothing to remove.
        XCTAssertFalse(model.canMoveSelectedAction(by: 1))
        XCTAssertFalse(model.canMoveSelectedAction(by: -1))
        model.removeSelectedActions()
        XCTAssertEqual(model.recipe.actions.count, 2)
        model.selectStep(recipe.actions[0].id)
        XCTAssertTrue(model.canMoveSelectedAction(by: 1))
        XCTAssertFalse(model.canMoveSelectedAction(by: -1))
        // Another profile starts again without one.
        let saved = try store.add(recipe, named: "Two")
        model.selectProfile(saved.id)
        XCTAssertNil(model.selectedStep)
    }

    /// Over and under the list of the actions, in both languages.
    func testTheNamesOfTheGroupsAndOfTheCommandsFitTheColumn() throws {
        for language in ["en", "it"] {
            let texts = try table(L10n.bundle, language)
            let groups = try ["geometry", "adjustments", "filters", "metadataShort"].map { try XCTUnwrap(texts["group.\($0)"]) }
            let commands = try ["moveUp", "moveDown", "remove"].map { try XCTUnwrap(texts["actions.\($0)"]) }
            for column in stride(from: CGFloat(200), through: 500, by: 10) {
                let size = ActionsPanel.tileFontSize(column: column, names: groups)
                XCTAssertGreaterThanOrEqual(size, 8)
                XCTAssertLessThanOrEqual(size, 11)
                // Four buttons with 4 points between them, in a column with 5 points at its sides. From the
                // narrowest column the window gives, every name is whole and the commands have theirs.
                guard column >= 260 else { continue }
                let room = (column - 2 * 5 - 3 * 4) / 4
                for name in groups {
                    let width = (name as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .medium)]).width
                    XCTAssertLessThanOrEqual(width, room, "\(name) in \(column)")
                }
                XCTAssertNotNil(ActionsPanel.commandGap(column: column, names: commands), "\(language) in \(column)")
            }
            // Where there is no room for the names, the commands are their icons.
            XCTAssertNil(ActionsPanel.commandGap(column: 200, names: commands))
        }
    }

    func testTheBoldPartsOfATextAreBold() {
        let text = ActionsPanel.emphasized("**One** two\nthree")
        XCTAssertEqual(String(text.characters), "One two\nthree")
        let bold = text.runs.filter { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }.map { String(text[$0.range].characters) }
        XCTAssertEqual(bold, ["One"])
    }

    func testAValueOfTheResizeTurnsItOn() {
        let model = ConversionModel(store: temporaryStore().store)
        XCTAssertFalse(model.recipe.resize.isEnabled)
        model.resizeStep.wrappedValue.params["width"] = .number(800)
        XCTAssertTrue(model.recipe.resize.isEnabled)
        model.recipe.resize.isEnabled = false
        // The same values again change nothing.
        model.resizeStep.wrappedValue = model.recipe.resize
        XCTAssertFalse(model.recipe.resize.isEnabled)
    }

    func testAValueOfTheWatermarkTurnsItOn() {
        let model = ConversionModel(store: temporaryStore().store)
        XCTAssertFalse(model.recipe.watermark.isEnabled)
        model.watermarkStep.wrappedValue.params["opacity"] = .number(33)
        XCTAssertTrue(model.recipe.watermark.isEnabled)
        model.recipe.watermark.isEnabled = false
        model.watermarkStep.wrappedValue = model.recipe.watermark
        XCTAssertFalse(model.recipe.watermark.isEnabled)
        // It is no part of the chain.
        XCTAssertTrue(model.recipe.actions.isEmpty)
    }

    func testAWatermarkWithoutItsFileSaysSo() throws {
        let dir = temporaryFolder()
        let model = try self.model(["a", "b"], in: dir)
        XCTAssertNil(model.watermarkProblem)
        model.recipe.watermark.isEnabled = true
        XCTAssertEqual(model.watermarkProblem, L10n.t("watermark.noFile"))
        // Every file says why it was not converted, and the panel on screen is the one to look at.
        XCTAssertEqual(model.panel, .actions)
        model.start(askingConflicts: false)
        XCTAssertEqual(model.panel, .watermark)
        waitUntil("the batch ends", timeout: 60) { model.summary != nil }
        let why = NamiConvertError.noFileChosen(.watermark).localizedDescription
        XCTAssertEqual(model.inputs.map(\.status), [.failed(why), .failed(why)])
        XCTAssertEqual(written(dir), [])
        waitUntil("the reason in place of the picture") { model.preview.image == nil && model.preview.message == why }
        // A file that is no longer there.
        let mark = dir.appendingPathComponent("mark.png")
        model.watermarkStep.wrappedValue.params["path"] = .text(mark.path)
        XCTAssertEqual(model.watermarkProblem, NamiConvertError.missingFile(mark.path).localizedDescription)
        // With its file the conversion goes, and the panel stays where the person is.
        try picture(mark, width: 12, height: 8)
        XCTAssertNil(model.watermarkProblem)
        model.panel = .actions
        model.start(askingConflicts: false)
        XCTAssertEqual(model.panel, .actions)
        waitUntil("the second batch ends", timeout: 60) { model.summary != nil }
        XCTAssertEqual(written(dir), ["a.jpg", "b.jpg"])
        // Off, a watermark without a file keeps nobody.
        model.recipe.watermark.params["path"] = .text("")
        model.recipe.watermark.isEnabled = false
        XCTAssertNil(model.watermarkProblem)
    }

    // MARK: Authors of the profiles

    func testAProfileSaysWhoseItIs() throws {
        let (store, defaults, dir) = temporaryStore("authors")
        XCTAssertEqual(store.origin(of: store.profiles[0]), L10n.t("profiles.builtIn"))
        // Nobody has written a name yet: the profile says nothing.
        let mine = try store.add(Recipe(), named: "Mine")
        XCTAssertEqual(store.origin(of: mine), "")
        // Once written, the name is the one of the profiles made here.
        defaults.set("  Ada  ", forKey: ConverterStore.userNameKey)
        XCTAssertEqual(store.origin(of: mine), L10n.f("profiles.author", "Ada"))
        let signed = try store.add(Recipe(actions: [ActionStep(.invert)]), named: "Signed")
        XCTAssertEqual(signed.recipe.author, "Ada")
        // It goes with the file, and stays the one of who made the profile.
        let file = dir.appendingPathComponent("out/mine.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try store.export(mine, to: file)
        let other = temporaryStore("authors-other")
        other.defaults.set("Bob", forKey: ConverterStore.userNameKey)
        other.store.importFiles([file])
        let received = try XCTUnwrap(other.store.userProfiles.first)
        XCTAssertEqual(other.store.origin(of: received), L10n.f("profiles.author", "Ada"))
        try other.store.update(received.id, with: Recipe(actions: [ActionStep(.addBorder)]))
        XCTAssertEqual(other.store.userProfiles.first?.recipe.author, "Ada")
        // The author is not a parameter: it does not make a profile look changed.
        let model = ConversionModel(store: other.store)
        model.selectProfile(received.id)
        XCTAssertFalse(model.isProfileModified)
    }

    /// The author each file of the folder of a store states.
    private func authors(in dir: URL) -> [String: String?] {
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "ncp" }
        return Dictionary(uniqueKeysWithValues: files.map { file in
            let object = (try? Data(contentsOf: file)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            return (file.deletingPathExtension().lastPathComponent, object?["author"] as? String)
        })
    }

    func testTheProfilesWithoutAnAuthorTakeTheNameWhenTheAppStarts() throws {
        let (store, defaults, dir) = temporaryStore("authors-start")
        try store.add(Recipe(actions: [ActionStep(.invert)]), named: "Mine")
        var other = Recipe(name: "Hers", actions: [ActionStep(.sepia)])
        other.author = "Bob"
        let files = temporaryFolder()
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        let hers = files.appendingPathComponent("Hers.ncp"), unknown = files.appendingPathComponent("Unknown.ncp")
        try other.profileData().write(to: hers)
        try Data(#"{"name": "Unknown", "actions": []}"#.utf8).write(to: unknown)
        store.importFiles([hers, unknown])
        XCTAssertEqual(authors(in: dir), ["Mine": nil, "Hers": "Bob", "Unknown": ""])
        // The app starts again after a name was written: the profile made here states it, the others are as they were.
        defaults.set("Ada", forKey: ConverterStore.userNameKey)
        let next = ConverterStore(defaults: defaults, directory: dir)
        XCTAssertEqual(authors(in: dir), ["Mine": "Ada", "Hers": "Bob", "Unknown": ""])
        XCTAssertEqual(next.userProfiles.map { next.origin(of: $0) }, [L10n.f("profiles.author", "Bob"), L10n.f("profiles.author", "Ada"), ""])
        XCTAssertEqual(next.userProfiles.first { $0.name == "Mine" }?.recipe.actions.map(\.kind), [.invert])
        // A name changed later signs nothing again.
        defaults.set("Eve", forKey: ConverterStore.userNameKey)
        _ = ConverterStore(defaults: defaults, directory: dir)
        XCTAssertEqual(authors(in: dir), ["Mine": "Ada", "Hers": "Bob", "Unknown": ""])
    }

    func testTheProfilesWithoutAnAuthorTakeTheNameOnceItIsWritten() throws {
        let (store, defaults, dir) = temporaryStore("authors-typed")
        store.nameRest = 0.4
        try store.add(Recipe(), named: "Mine")
        // One key after the other, as in a text field: the list follows, the file waits for the whole name.
        for name in ["A", "Ad", "Ada"] {
            defaults.set(name, forKey: ConverterStore.userNameKey)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
            XCTAssertEqual(authors(in: dir), ["Mine": nil])
            XCTAssertEqual(store.origin(of: store.userProfiles[0]), L10n.f("profiles.author", name))
        }
        waitUntil("the file states the author") { self.authors(in: dir) == ["Mine": "Ada"] }
        XCTAssertEqual(store.userProfiles.map(\.recipe.author), ["Ada"])
        // Another setting of the app, or another name, leaves the files alone.
        let written = try Data(contentsOf: dir.appendingPathComponent("Mine.ncp"))
        defaults.set(true, forKey: "something")
        defaults.set("Eve", forKey: ConverterStore.userNameKey)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.7))
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("Mine.ncp")), written)
        XCTAssertEqual(store.origin(of: store.userProfiles[0]), L10n.f("profiles.author", "Ada"))
        // Without a name the next one is unsigned, and stays so.
        defaults.removeObject(forKey: ConverterStore.userNameKey)
        try store.add(Recipe(), named: "Nobody")
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.7))
        XCTAssertEqual(authors(in: dir), ["Mine": "Ada", "Nobody": nil])
        XCTAssertEqual(store.origin(of: try XCTUnwrap(store.userProfiles.last)), "")
    }

    func testAProfileNeverReplacesTheFilesThatExist() throws {
        let store = temporaryStore().store
        let model = ConversionModel(store: store)
        model.recipe.output.conflictPolicy = .replace
        let saved = try store.add(model.recipe, named: "Careful")
        XCTAssertEqual(store.profile(saved.id)?.recipe.output.conflictPolicy, .rename)
    }

    func testTheWindowKeepsItsParts() {
        let first = temporaryStore("layout")
        XCTAssertEqual(first.store.layout.columns, 0.4)
        XCTAssertTrue(first.store.layout.showsPreview)
        first.store.layout.columns = 0.35
        first.store.layout.showsPreview = false
        first.store.showsDestination = false
        let second = ConverterStore(defaults: first.defaults, directory: first.dir)
        XCTAssertEqual(second.layout, first.store.layout)
        XCTAssertFalse(second.showsDestination)
    }

    // MARK: Controls

    func testADragChangesANumber() {
        // A short range is crossed in 400 points, one step at a time.
        var percent = Scrubber(range: 0...100, step: 1, integer: false, value: 50)
        XCTAssertEqual(percent.move(by: 4), 51)
        // A slow drag adds up.
        XCTAssertEqual((0..<4).map { _ in percent.move(by: 1) }.last, 52)
        XCTAssertEqual(percent.move(by: 4_000), 100)
        XCTAssertEqual(percent.move(by: -4, factor: 10), 90)
        XCTAssertEqual(percent.move(by: -9_000), 0)
        // In a long range a point is a step.
        var pixels = Scrubber(range: 1...100_000, step: 1, integer: true, value: 1_920)
        XCTAssertEqual(pixels.move(by: 30), 1_950)
        XCTAssertEqual(pixels.move(by: 1, factor: 0.1), 1_950)
        // No leftovers of the multiplication.
        XCTAssertEqual(Scrubber.rounded(0.30000000000000004, step: 0.1, integer: false), 0.3)
        XCTAssertEqual(Scrubber.rounded(7.4, step: 5, integer: false), 5)
        XCTAssertEqual(Scrubber.rounded(2.6, step: 0.5, integer: true), 3)
        XCTAssertEqual([Scrubber.factor([]), Scrubber.factor(.shift), Scrubber.factor(.option)], [1, 10, 0.1])
    }

    func testAUnitNeverGoesOnALineOfItsOwn() {
        XCTAssertEqual(NumberRow.wrapped("Distanza dai bordi (%)"), "Distanza dai bordi\u{00A0}(%)")
        XCTAssertEqual(NumberRow.wrapped("Velocità (10 = massima)"), "Velocità (10 = massima)")
        XCTAssertEqual(NumberRow.wrapped("Angolo"), "Angolo")
    }

    func testTheTwoPartsKeepTheirSmallestLength() {
        func first(_ fraction: Double, _ total: CGFloat) -> CGFloat {
            Split<Color, Color>.length(fraction, total: total, gap: 10, minFirst: 200, minSecond: 300)
        }
        XCTAssertEqual(first(0.4, 1_010), 400)
        XCTAssertEqual(first(0.05, 1_010), 200)
        XCTAssertEqual(first(0.99, 1_010), 700)
        // Not enough for both: each gives up its share.
        XCTAssertEqual(first(0.4, 260), 100)
        XCTAssertEqual(first(0.4, 0), 0)
    }

    func testAMenuHasTheEntriesOfTheMoment() throws {
        var chosen = ""
        let menu = MenuAreaView.menu([.item("One", isOn: true) { chosen = "One" }, .divider,
                                      .submenu("More", [.item("Two", isEnabled: false) {}, .item("Three") { chosen = "Three" }])])
        XCTAssertEqual(menu.items.map(\.title), ["One", "", "More"])
        XCTAssertEqual(menu.items.map(\.isSeparatorItem), [false, true, false])
        XCTAssertEqual(menu.items[0].state, .on)
        let more = try XCTUnwrap(menu.items[2].submenu)
        XCTAssertEqual(more.items.map(\.isEnabled), [false, true])
        _ = more.items[1].target?.perform(try XCTUnwrap(more.items[1].action))
        XCTAssertEqual(chosen, "Three")
    }

    func testAMenuOpensWhereThereIsRoom() {
        let screen = NSRect(x: 0, y: 40, width: 1_440, height: 820)
        func opensUp(_ height: CGFloat, at y: CGFloat) -> Bool { MenuAreaView.opensUp(height, button: NSRect(x: 100, y: y, width: 70, height: 42), screen: screen) }
        // Under the button while it fits there.
        XCTAssertFalse(opensUp(300, at: 600))
        XCTAssertFalse(opensUp(300, at: 345))
        XCTAssertTrue(opensUp(300, at: 344))
        // Too tall for both sides: where there is more room.
        XCTAssertFalse(opensUp(900, at: 500))
        XCTAssertTrue(opensUp(900, at: 200))
        // A screen beside the main one has its own coordinates.
        XCTAssertTrue(MenuAreaView.opensUp(300, button: NSRect(x: -500, y: -300, width: 70, height: 42), screen: NSRect(x: -1_000, y: -400, width: 1_000, height: 800)))
    }

    /// The text of a sign ⓘ is whole: as wide as it needs, within its limit, and as tall as its lines.
    func testTheTextOfASignIsWhole() throws {
        var texts = ["Short.", String(repeating: "word ", count: 90).trimmingCharacters(in: .whitespaces)]
        for language in ["en", "it"] { texts.append(try XCTUnwrap(table(L10n.bundle, language)["resize.firstHelp"])) }
        for text in texts {
            let page = InfoSignButton.page(text)
            let label = try XCTUnwrap(page.view.subviews.first as? NSTextField)
            XCTAssertEqual(label.stringValue, text)
            let room = label.frame.size
            XCTAssertLessThanOrEqual(room.width, InfoSignButton.widestText)
            let needed = (text as NSString).boundingRect(with: NSSize(width: room.width - 4, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                         attributes: [.font: try XCTUnwrap(label.font)])
            XCTAssertGreaterThanOrEqual(room.height, needed.height.rounded(.down), text)
            XCTAssertLessThan(room.height, needed.height + 20, text)
            // The text has a margin on every side, and the sign asks for a page of that size.
            XCTAssertEqual(page.preferredContentSize, page.view.frame.size)
            XCTAssertTrue(page.view.bounds.insetBy(dx: 10, dy: 10).contains(label.frame), text)
        }
        XCTAssertLessThan(InfoSignButton.page("Short.").view.frame.width, 80)
        // The sign tells the text to VoiceOver as well.
        let sign = InfoSignButton("One")
        XCTAssertEqual(sign.accessibilityHelp(), "One")
        sign.text = "Two"
        XCTAssertEqual(sign.accessibilityHelp(), "Two")
    }

    func testANameOfAProfileStopsAtItsLimit() {
        let field = NSTextField(string: String(repeating: "x", count: 60))
        NameLimit().controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
        XCTAssertEqual(field.stringValue.count, ProfileStore.maxNameLength)
        XCTAssertEqual(ProfileStore.maxNameLength, 40)
    }

    // MARK: Pills of the pattern

    func testAPatternIsShownAsPillsAndText() {
        let objects = PatternToken.objects(for: "{name}_{date:yyyy}-###\\#x")
        let pills = objects.compactMap { $0 as? PatternToken }
        XCTAssertEqual(pills.map(\.raw), ["{name}", "{date:yyyy}", "###"])
        XCTAssertEqual(objects.compactMap { $0 as? String }, ["_", "-", "\\#x"])
        XCTAssertEqual(objects.count, 6)
        // The content of the field is the pattern, whatever was written.
        for pattern in ["", "plain", "{name}", "#", "a##b#", "{nope}{name}", "{Name}_{date:dd/MM}", "\\{name}", "{{name}", "{name"] {
            XCTAssertEqual(PatternToken.pattern(of: PatternToken.objects(for: pattern)), pattern, pattern)
        }
        XCTAssertEqual(PatternToken.pattern(of: "typed"), "typed")
        XCTAssertEqual(PatternToken.pattern(of: nil), "")
        // A pill says what it stands for, with its format; a counter shows its digits.
        XCTAssertFalse(pills[0].label.hasPrefix("token."))
        XCTAssertTrue(pills[1].label.hasSuffix(": yyyy"))
        XCTAssertTrue(pills[2].label.hasSuffix(" 001"))
        XCTAssertTrue(PatternToken.counter("#").label.hasSuffix(" 1"))
        // What is not a placeholder stays text.
        XCTAssertEqual(PatternToken.pills(of: PatternToken.objects(for: "{nope}\\#")), [])
        // The pills on offer: every placeholder and a counter, each with its own name.
        let palette = PatternToken.palette
        XCTAssertEqual(palette.map(\.raw), FileNamer.tokens.map { "{\($0)}" } + ["###"])
        XCTAssertEqual(Set(palette.map(\.label)).count, palette.count)
    }

    func testEveryPillHasItsNameInBothLanguages() throws {
        for language in ["en", "it"] {
            let texts = try table(L10n.bundle, language)
            for key in FileNamer.tokens + ["counter"] { XCTAssertNotNil(texts["token.\(key)"], "\(language): token.\(key)") }
        }
    }

    func testTheCaretGoesAfterTheNewPill() {
        func caret(_ known: [String], _ pattern: String) -> Int {
            PatternField.Coordinator.caret(after: known, in: PatternToken.objects(for: pattern))
        }
        // In the text of the field a pill is one character.
        XCTAssertEqual(caret([], "ab{name}cd"), 3)
        XCTAssertEqual(caret(["{name}"], "{name}_{date}xyz"), 3)
        XCTAssertEqual(caret(["{date}"], "{name}_{date}"), 1)
        XCTAssertEqual(caret(["{name}"], "{name}_###"), 3)
        // Nothing new: at the end.
        XCTAssertEqual(caret(["{name}"], "{name}_x"), 3)
        XCTAssertEqual(caret([], "plain"), 5)
    }

    /// The folder gives way when the columns don't fit; the name and the state never do.
    func testColumnsFitTheRoom() {
        let widths = ConversionModel.ColumnWidths(name: 200, folder: 600, status: 134)
        XCTAssertEqual(FileTable.fitted(widths, in: 1_000), widths)
        XCTAssertEqual(FileTable.fitted(widths, in: 800), .init(name: 200, folder: 466, status: 134))
        XCTAssertEqual(FileTable.fitted(widths, in: 300), .init(name: 200, folder: 160, status: 134))
        let short = ConversionModel.ColumnWidths(name: 700, folder: 120, status: 134)
        XCTAssertEqual(FileTable.fitted(short, in: 300), short)
    }
}
