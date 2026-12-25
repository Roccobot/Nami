import XCTest
import ImageIO
@testable import NamiConvertCore

/// Values that a preset, a file or a hand can bring: nothing stops the app, and an error has a text to show.
final class RobustnessTests: XCTestCase {
    private func file(_ name: String = "photo.jpg", index: Int = 0) -> FileContext {
        FileContext(url: URL(fileURLWithPath: "/tmp/folder/\(name)"), index: index, sourceSize: CGSize(width: 160, height: 120))
    }

    private func message(_ s: BatchSummary) -> String {
        if case .failed(let m)? = s.results.first?.status { return m }
        return "status: \(String(describing: s.results.first?.status))"
    }

    // MARK: Names

    func testOddPatternsGiveAName() async {
        let namer = FileNamer()
        XCTAssertEqual(namer.expand("{}", file: file(), outputSize: .zero), "{}")
        XCTAssertEqual(namer.expand("{{name}", file: file(), outputSize: .zero), "{name}")
        XCTAssertEqual(namer.expand("{unknown}", file: file(), outputSize: .zero), "{unknown}")
        XCTAssertEqual(namer.expand("{NAME}_{ Ext }", file: file(), outputSize: .zero), "photo_jpg")
        XCTAssertEqual(namer.expand("\\#{name}", file: file(), outputSize: .zero), "#photo")
        for pattern in ["{}", "{", "}", "{{", "{name", "{:}", "{ }", "{date:}", "{taken:}", "#", "\\", "\\#", "{}{}{", "", " ", ".", "..", "/", ":"] {
            let name = namer.fileName(pattern: pattern, file: file(), outputSize: .zero, ext: "jpg", letterCase: .unchanged)
            XCTAssertTrue(name.hasSuffix(".jpg") && name.count > 4, "pattern '\(pattern)' gave '\(name)'")
            XCTAssertFalse(name.contains("/") || name.contains(":"), "pattern '\(pattern)' gave '\(name)'")
        }
        // A whole conversion with the pattern that used to stop the app.
        let dir = Fixture.tempDir()
        var r = recipe(format: .jpeg, folder: dir.appendingPathComponent("out"))
        r.output.filenamePattern = "{}"
        let s = await convert([Fixture.png(in: dir)], r)
        XCTAssertEqual(s.results.first?.outputs.first?.lastPathComponent, "{}.jpg")
    }

    func testCounterStaysInRange() {
        XCTAssertEqual(FileNamer.counterText(1, index: 4, digits: 3), "005")
        XCTAssertEqual(FileNamer.counterText(Int.max, index: 10, digits: 3), String(Int.max))
        XCTAssertFalse(FileNamer.counterText(Int.min, index: -10, digits: 3).isEmpty)
        XCTAssertEqual(FileNamer.counterText(1, index: 0, digits: 5_000).count, 20)
        var o = OutputSettings()
        o.counterStart = Int.max
        XCTAssertEqual(o.sanitized().counterStart, OutputSettings.counterRange.upperBound)
        o.counterStart = Int.min
        XCTAssertEqual(o.sanitized().counterStart, 0)
        let name = FileNamer(counterStart: 7).fileName(pattern: "{name}_" + String(repeating: "#", count: 5_000), file: file(index: 2),
                                                      outputSize: .zero, ext: "png", letterCase: .unchanged)
        XCTAssertEqual(name, "photo_" + String(repeating: "0", count: 19) + "9.png")
    }

    func testLongNamesFitEveryDisk() async {
        let namer = FileNamer()
        for unit in ["a", "é", "日", "👩‍👩‍👧‍👦"] {
            let name = namer.fileName(pattern: String(repeating: unit, count: 400), file: file(), outputSize: .zero, ext: "jpeg", letterCase: .unchanged)
            XCTAssertLessThanOrEqual(name.utf8.count, FileNamer.maxNameBytes)
            XCTAssertTrue(name.hasSuffix(".jpeg"))
            // Cut at a whole character: the name is still made of the unit.
            XCTAssertTrue(name.dropLast(5).allSatisfy { String($0) == unit }, "cut in the middle of '\(unit)'")
        }
        // Written twice: the second file gets `_1` and still fits.
        let dir = Fixture.tempDir()
        var r = recipe(format: .jpeg, folder: dir.appendingPathComponent("out"))
        r.output.filenamePattern = String(repeating: "é", count: 400)
        let input = Fixture.png(in: dir)
        let first = await convert([input], r), second = await convert([input], r)
        XCTAssertEqual([first.converted, second.converted], [1, 1], "\(message(first)) / \(message(second))")
        XCTAssertTrue(second.results.first?.outputs.first?.lastPathComponent.hasSuffix("_1.jpg") ?? false)
    }

    func testNamesAreCleaned() {
        XCTAssertEqual(FileNamer.cleaned("a/b\\c:d\ne\u{07}f\tg"), "a-b-c-d ef g")
        XCTAssertEqual(FileNamer.cleaned("  title \u{0}\u{1B} "), "title")
        let namer = FileNamer()
        for pattern in [".", "..", "\u{07}", "   "] {
            XCTAssertEqual(namer.fileName(pattern: pattern, file: file(), outputSize: .zero, ext: "png", letterCase: .unchanged), "photo.png")
        }
        XCTAssertEqual(OutputSettings.folderName("../.."), "..-..")
        XCTAssertEqual(OutputSettings.folderName(".."), "")
        XCTAssertEqual(OutputSettings.folderName(" a/b:c "), "a-b-c")
    }

    // MARK: Parameters

    func testEveryNumberLandsInsideItsRange() {
        for kind in ActionKind.allCases {
            for (key, value) in kind.defaultParams {
                guard let fallback = value.number else { continue }
                for extreme in [1e300, -1e300, Double.greatestFiniteMagnitude] {
                    let v = ActionStep(kind, params: [key: .number(extreme)]).number(key)
                    XCTAssertTrue(v.isFinite, "\(kind).\(key)")
                    switch ActionKind.checks[kind]?[key] {
                    case .range(let r)?, .wrap(let r)?: XCTAssertTrue(r.contains(v), "\(kind).\(key) = \(v) with \(extreme)")
                    default: break
                    }
                }
                for broken in [Double.nan, .infinity, -.infinity] {
                    XCTAssertEqual(ActionStep(kind, params: [key: .number(broken)]).number(key), fallback, "\(kind).\(key)")
                }
            }
            for (key, value) in kind.defaultParams {
                guard let fallback = value.text, case .choices? = ActionKind.checks[kind]?[key] else { continue }
                XCTAssertEqual(ActionStep(kind, params: [key: .text("no such choice")]).text(key), fallback, "\(kind).\(key)")
            }
        }
        XCTAssertEqual(ActionStep(.rotate, params: ["angle": .number(725)]).number("angle"),
                       ActionStep(.rotate, params: ["angle": .number(5)]).number("angle"), accuracy: 1e-9)
        let far = RGBAColor(red: 7, green: -3, blue: .nan, alpha: .infinity).clamped
        XCTAssertEqual([far.red, far.green, far.blue, far.alpha], [1, 0, 0, 1])
    }

    func testExtremeValuesNeverStopTheBatch() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 64, height: 48, alpha: true)
        // A low ceiling: a size that grows out of hand is an error at once, not a wait.
        let converter = NamiConverter(options: .init(maxImagePixels: 2_000_000))
        for extreme in [1e300, -1e300, Double.nan, Double.infinity, 0] {
            await withTaskGroup(of: (ActionKind, BatchSummary).self) { group in
                for kind in ActionKind.allCases {
                    var params: [String: ParamValue] = [:]
                    for (key, value) in kind.defaultParams where value.number != nil { params[key] = .number(extreme) }
                    let r = recipe([ActionStep(kind, params: params)], folder: dir.appendingPathComponent("out-\(kind.rawValue)-\(abs(extreme.hashValue))"))
                    group.addTask { (kind, await converter.run([input], recipe: r)) }
                }
                for await (kind, s) in group {
                    XCTAssertEqual(s.results.count, 1, "\(kind) with \(extreme)")
                    XCTAssertEqual(s.converted + s.failed, 1, "\(kind) with \(extreme): \(String(describing: s.results.first?.status))")
                }
            }
        }
    }

    func testPresetWithValuesOutOfRange() async throws {
        let json = ##"""
        {"version": 1, "name": "odd",
         "actions": [{"kind": "resize", "params": {"mode": "nonsense", "width": 1e308, "height": -1e308, "megapixels": -5}},
                     {"kind": "rotate", "params": {"angle": 1e300}},
                     {"kind": "gaussianBlur", "params": {"radius": 1e300}}],
         "output": {"format": "webp", "counterStart": 9223372036854775807, "subfolderName": "..", "filenamePattern": "{}{",
                    "flattenColor": "#12345", "conflictPolicy": "nonsense", "letterCase": 12,
                    "formats": {"jpeg": {"quality": 100000}, "webp": {"quality": -8, "method": 99}, "jpegXL": {"effort": -3},
                                "avif": {"quality": 1000}, "heic": {"quality": -1},
                                "gif": {"loopCount": 1000000000000, "defaultFrameDelay": -4}}}}
        """##
        let preset = try Recipe(jsonData: Data(json.utf8))
        let o = preset.sanitized().output
        XCTAssertEqual(o.counterStart, 999_999_999)
        XCTAssertEqual(o.subfolderName, "")
        XCTAssertEqual(o.flattenColor, .white)
        XCTAssertEqual(o.conflictPolicy, .rename)
        XCTAssertEqual(o.letterCase, .unchanged)
        XCTAssertEqual([o.formats.jpeg.quality, o.formats.webp.quality, o.formats.webp.method, o.formats.jpegXL.effort,
                        o.formats.avif.quality, o.formats.heic.quality, o.formats.gif.loopCount], [100, 0, 6, 1, 100, 0, 65_535])
        XCTAssertEqual(o.formats.gif.defaultFrameDelay, 0.1)
        // The preset runs: the values the actions see are inside their ranges.
        let dir = Fixture.tempDir()
        var r = preset
        r.output.destination = .folder
        r.output.folderPath = dir.appendingPathComponent("out").path
        let s = await NamiConverter(options: .init(maxImagePixels: 4_000_000)).run([Fixture.png(in: dir, width: 64, height: 48)], recipe: r)
        XCTAssertEqual(s.converted + s.failed, 1)
        // A newer version of the format is refused with its own error.
        XCTAssertThrowsError(try Recipe(jsonData: Data(#"{"version": 99}"#.utf8))) {
            XCTAssertEqual($0 as? NamiConvertError, .unsupportedPresetVersion(99))
        }
    }

    // MARK: Sizes

    func testImageTooLarge() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        let tooLarge = NamiConvertError.imageTooLarge.localizedDescription
        // The original is larger than the ceiling.
        let small = NamiConverter(options: .init(maxImagePixels: 10_000))
        let a = await small.run([input], recipe: recipe(folder: dir.appendingPathComponent("a")))
        XCTAssertEqual(message(a), tooLarge)
        // The original fits, the result of an action does not.
        let medium = NamiConverter(options: .init(maxImagePixels: 100_000))
        let grow = ActionStep(.resize, params: ["mode": .text("width"), "width": .number(4_000)])
        let b = await medium.run([input], recipe: recipe([grow], folder: dir.appendingPathComponent("b")))
        XCTAssertEqual(message(b), tooLarge)
        let c = await medium.run([input], recipe: recipe(folder: dir.appendingPathComponent("c")))
        XCTAssertEqual(c.converted, 1)
        // The side has a ceiling of its own, whatever the area.
        XCTAssertThrowsError(try ImageLimits(maxPixels: 1e12).check(width: 1_000_001, height: 1))
        XCTAssertNoThrow(try ImageLimits(maxPixels: 1e12).check(width: 1_000_000, height: 1))
        XCTAssertThrowsError(try ImageLimits().check(width: .infinity, height: 1))
        XCTAssertThrowsError(try ImageLimits().check(width: .nan, height: 1))
    }

    func testFramesOfAnAnimationHaveACeiling() async {
        let dir = Fixture.tempDir()
        let frames = (0..<4).map { Fixture.image(width: 160, height: 120, border: $0 * 8) }
        let gif = Fixture.write(frames, to: dir.appendingPathComponent("anim.gif"), type: "com.compuserve.gif")
        // One frame is 76,800 bytes: two do not fit.
        let converter = NamiConverter(options: .init(maxFrameBytes: 100_000))
        let whole = await converter.run([gif], recipe: recipe(format: .webp, folder: dir.appendingPathComponent("a")))
        XCTAssertEqual(message(whole), NamiConvertError.imageTooLarge.localizedDescription)
        var still = recipe(format: .webp, folder: dir.appendingPathComponent("b"))
        still.output.keepAnimation = false
        let one = await converter.run([gif], recipe: still)
        XCTAssertEqual(one.converted, 1)
    }

    func testLongestSideOfAFormat() async {
        let dir = Fixture.tempDir()
        func strip(_ side: Int) -> URL {
            Fixture.write([Fixture.image(width: side, height: 4)], to: dir.appendingPathComponent("w\(side).png"), type: "public.png")
        }
        func run(_ input: URL, _ format: OutputFormat, _ steps: [ActionStep] = []) async -> BatchSummary {
            await convert([input], recipe(steps, format: format, folder: dir.appendingPathComponent("out-\(format.rawValue)-\(steps.count)")))
        }
        let wide = strip(16_400)
        let webp = await run(wide, .webp)
        XCTAssertEqual(message(webp), NamiConvertError.sideTooLong("WebP", 16_383).localizedDescription)
        XCTAssertTrue(message(webp).contains("WebP"))
        let reduced = await run(wide, .webp, [ActionStep(.resize, params: ["mode": .text("width"), "width": .number(16_383)])])
        XCTAssertEqual(reduced.converted, 1, message(reduced))
        let png = await run(wide, .png)
        XCTAssertEqual(png.converted, 1)
        let wider = strip(65_520)
        let gif = await run(wider, .gif)
        XCTAssertEqual(message(gif), NamiConvertError.sideTooLong("GIF", 65_500).localizedDescription)
        let jpeg = await run(wider, .jpeg)
        XCTAssertEqual(jpeg.converted, 1, message(jpeg))
        let widest = strip(65_536)
        let jpegTooWide = await run(widest, .jpeg)
        XCTAssertEqual(message(jpegTooWide), NamiConvertError.sideTooLong("JPEG", 65_535).localizedDescription)
    }

    func testTextTooLarge() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 4_000, height: 3_000)
        let step = ActionStep(.text, params: ["text": .text(String(repeating: "Nami ", count: 400)), "size": .number(100), "sizeUnit": .text("percentShortest")])
        let s = await convert([input], recipe([step], folder: dir.appendingPathComponent("out")))
        XCTAssertEqual(message(s), NamiConvertError.textTooLarge.localizedDescription)
    }

    func testAspectRatioForms() async {
        for (text, ratio) in [("16:9", 16.0 / 9), ("16/9", 16.0 / 9), ("16x9", 16.0 / 9), ("16×9", 16.0 / 9), ("3 : 2", 1.5), ("1,5", 1.5), ("1.5", 1.5), ("2", 2)] {
            XCTAssertEqual(ResizeMath.aspectRatio(text) ?? 0, ratio, accuracy: 1e-9, text)
        }
        for text in ["", " ", "abc", "0:1", "1:0", "-2:1", "1:2:3", "inf", "nan", "1e400", ":", "16:"] {
            XCTAssertNil(ResizeMath.aspectRatio(text), "'\(text)'")
        }
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        let square = await convert([input], recipe([ActionStep(.aspectPad, params: ["ratio": .text("1:1")])], folder: dir.appendingPathComponent("a")))
        if let out = square.results.first?.outputs.first {
            let p = Fixture.pixels(out)
            XCTAssertEqual([p.width, p.height], [160, 160])
        } else { XCTFail(message(square)) }
        let wrong = await convert([input], recipe([ActionStep(.aspectPad, params: ["ratio": .text("wide")])], folder: dir.appendingPathComponent("b")))
        XCTAssertEqual(message(wrong), NamiConvertError.invalidParameter("wide").localizedDescription)
    }

    func testAMatrixWithTheWrongNumberOfWeightsSaysHowManyItNeeds() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        for (size, count, weights) in [("3", 9, "1,2,3"), ("5", 25, "0,-1,0, -1,5,-1, 0,-1,0"), ("3", 9, "")] {
            let step = ActionStep(.customMatrix, params: ["size": .text(size), "weights": .text(weights)])
            let s = await convert([input], recipe([step], folder: dir.appendingPathComponent("out-\(size)-\(weights.count)")))
            XCTAssertEqual(message(s), NamiConvertError.matrixWeights(count).localizedDescription, "\(size): '\(weights)'")
        }
        XCTAssertTrue(NamiConvertError.matrixWeights(25).localizedDescription.contains("25"))
    }

    // MARK: Profiles

    func testProfileFromAFile() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        func run(_ path: String, _ name: String) async -> BatchSummary {
            let step = ActionStep(.convertProfile, params: ["profile": .text("file"), "path": .text(path)])
            return await convert([input], recipe([step], folder: dir.appendingPathComponent(name)))
        }
        let profiles = "/System/Library/ColorSync/Profiles/"
        // A CMYK profile cannot be written to an RGB file, a text file is no profile, a missing file is missing.
        let cmyk = profiles + "Generic CMYK Profile.icc"
        if FileManager.default.fileExists(atPath: cmyk) {
            let s = await run(cmyk, "cmyk")
            XCTAssertEqual(message(s), NamiConvertError.invalidProfile(cmyk).localizedDescription)
        }
        let text = dir.appendingPathComponent("not-a-profile.icc")
        try? Data("hello".utf8).write(to: text)
        let notProfile = await run(text.path, "text")
        XCTAssertEqual(message(notProfile), NamiConvertError.invalidProfile(text.path).localizedDescription)
        let missing = await run("/nonexistent/profile.icc", "missing")
        XCTAssertEqual(message(missing), NamiConvertError.invalidProfile("/nonexistent/profile.icc").localizedDescription)
        let p3 = profiles + "Display P3.icc"
        if FileManager.default.fileExists(atPath: p3) {
            let s = await run(p3, "p3")
            XCTAssertEqual(s.converted, 1, message(s))
            if let out = s.results.first?.outputs.first {
                XCTAssertTrue((Fixture.properties(out)["ProfileName"] as? String ?? "").contains("P3"))
            }
        }
    }

    // MARK: Memory

    func testMemoryEstimate() {
        let photo = CGSize(width: 6_000, height: 4_000)
        func bytes(_ steps: [ActionStep] = [], frames: Int = 1, deep: Bool = false, format: OutputFormat = .jpeg, size: CGSize? = nil) -> UInt64 {
            MemoryEstimate.bytes(source: size ?? photo, dpi: 72, frames: frames, deep: deep, steps: steps, format: format)
        }
        let plain = bytes()
        XCTAssertEqual(plain, 6_000 * 4_000 * 16)
        // The encoders that need more memory than the drawing count for more.
        XCTAssertGreaterThan(bytes(format: .libheif), 2 * plain)
        // The largest size along the chain counts, not the last one.
        let up = ActionStep(.resize, params: ["mode": .text("width"), "width": .number(12_000)])
        let down = ActionStep(.resize, params: ["mode": .text("width"), "width": .number(600)])
        XCTAssertGreaterThan(bytes([up]), plain)
        XCTAssertEqual(bytes([down]), plain)
        XCTAssertEqual(bytes([up, down]), bytes([up]))
        XCTAssertGreaterThan(bytes([down, up]), plain)
        // A disabled action does not count.
        XCTAssertEqual(bytes([ActionStep(.resize, params: ["mode": .text("width"), "width": .number(12_000)], isEnabled: false)]), plain)
        // The frames of an animation stay in memory together.
        XCTAssertGreaterThan(bytes(frames: 10, format: .gif), bytes(frames: 1, format: .gif))
        XCTAssertGreaterThan(bytes(frames: 10, format: .webp), bytes(frames: 10, format: .gif))
        XCTAssertGreaterThan(bytes(frames: 10, deep: true, format: .tiff), bytes(frames: 10, format: .tiff))
        // Sizes that make no sense give a number, never a stop.
        for size in [CGSize(width: 1e308, height: 1e308), CGSize(width: Double.infinity, height: 10), CGSize(width: Double.nan, height: 10), CGSize(width: -5, height: -5), .zero] {
            _ = bytes([up], frames: Int.max, size: size)
        }
        XCTAssertEqual(bytes(size: CGSize(width: 1e308, height: 1e308)), .max)
    }

    func testTinyMemoryBudgetStillConvertsEveryFile() async {
        let dir = Fixture.tempDir()
        let inputs = (0..<6).map { Fixture.png(in: dir, name: "f\($0)") }
        let s = await NamiConverter(options: .init(memoryBudget: 1)).run(inputs, recipe: recipe(format: .jpeg, folder: dir.appendingPathComponent("out")))
        XCTAssertEqual(s.converted, 6)
    }
}
