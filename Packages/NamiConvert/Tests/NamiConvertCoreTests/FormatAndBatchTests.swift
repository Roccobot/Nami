import XCTest
import ImageIO
@testable import NamiConvertCore

/// A test for every output format.
final class OutputFormatTests: XCTestCase {
    func roundTrip(_ format: OutputFormat, source: ((URL) -> URL)? = nil) async -> (URL, [String: Any])? {
        let dir = Fixture.tempDir()
        let input = source?(dir) ?? Fixture.png(in: dir)
        let s = await convert([input], recipe([ActionStep(.resize, params: ["width": .number(100), "height": .number(100)])],
                                              format: format, folder: dir.appendingPathComponent("out")))
        guard s.converted == 1, let out = s.results.first?.outputs.first else {
            XCTFail("\(format): \(String(describing: s.results.first?.status))"); return nil
        }
        XCTAssertEqual(out.pathExtension, format.fileExtension)
        let src = CGImageSourceCreateWithURL(out as CFURL, nil)!
        XCTAssertEqual(CGImageSourceGetType(src) as String?, format.typeIdentifier)
        let p = Fixture.pixels(out)
        XCTAssertEqual([p.width, p.height], [100, 75])
        return (out, Fixture.properties(out))
    }

    func testJPEG() async {
        guard let (out, _) = await roundTrip(.jpeg) else { return }
        // Red is still red after the compression.
        let px = Fixture.pixels(out).at(5, 70)
        XCTAssertGreaterThan(px[0], 200); XCTAssertLessThan(px[1], 60)
    }
    func testJPEGQualityChangesSize() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 400, height: 300)
        var low = recipe(format: .jpeg, folder: dir.appendingPathComponent("low")); low.output.formats.jpeg.quality = 20
        var high = recipe(format: .jpeg, folder: dir.appendingPathComponent("high")); high.output.formats.jpeg.quality = 100
        let a = await convert([input], low), b = await convert([input], high)
        XCTAssertLessThan(a.outputBytes, b.outputBytes)
    }
    func testPNG() async { _ = await roundTrip(.png) }
    func testTIFF() async {
        guard let (_, p) = await roundTrip(.tiff) else { return }
        XCTAssertEqual((p["{TIFF}"] as? [String: Any])?["Compression"] as? Int, 5)
    }
    func testGIF() async { _ = await roundTrip(.gif) }
    func testAVIF() async throws {
        try XCTSkipUnless(OutputFormat.avif.isWritable, "This macOS does not write AVIF")
        _ = await roundTrip(.avif)
    }
    /// Pixels of a PNG output of the same recipe: the reference for the lossless formats.
    func reference(_ input: URL, in dir: URL) async -> Fixture.Pixels? {
        let s = await convert([input], recipe([ActionStep(.resize, params: ["width": .number(100), "height": .number(100)])],
                                              format: .png, folder: dir.appendingPathComponent("ref")))
        return s.results.first?.outputs.first.map { Fixture.pixels($0) }
    }

    func testWebPLosslessByDefault() async {
        XCTAssertTrue(OutputFormat.webp.isWritable)
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, border: 10, alpha: true)
        guard let (out, _) = await roundTrip(.webp, source: { _ in input }), let ref = await reference(input, in: dir) else { return }
        let p = Fixture.pixels(out)
        XCTAssertFalse(p.differs(from: ref, by: 1), "lossless WebP must give the same pixels")
        XCTAssertEqual(p.at(1, 1)[3], 0, "the transparency stays")
    }
    func testWebPLossyQuality() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 400, height: 300)
        var lossy = recipe(format: .webp, folder: dir.appendingPathComponent("lossy"))
        lossy.output.formats.webp.lossless = false; lossy.output.formats.webp.quality = 40
        let a = await convert([input], lossy), b = await convert([input], recipe(format: .webp, folder: dir.appendingPathComponent("ll")))
        XCTAssertEqual(a.converted, 1); XCTAssertLessThan(a.outputBytes, b.outputBytes)
        let px = Fixture.pixels(a.results[0].outputs[0]).at(20, 280)
        XCTAssertGreaterThan(px[0], 200); XCTAssertLessThan(px[1], 60)
    }
    func testJPEGXLLosslessByDefault() async {
        XCTAssertTrue(OutputFormat.jpegXL.isWritable)
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, border: 10, alpha: true)
        guard let (out, _) = await roundTrip(.jpegXL, source: { _ in input }), let ref = await reference(input, in: dir) else { return }
        let p = Fixture.pixels(out)
        XCTAssertFalse(p.differs(from: ref, by: 1), "lossless JPEG XL must give the same pixels")
        XCTAssertEqual(p.at(1, 1)[3], 0, "the transparency stays")
    }
    func testJPEGXLLossyQuality() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 400, height: 300)
        var lossy = recipe(format: .jpegXL, folder: dir.appendingPathComponent("lossy"))
        lossy.output.formats.jpegXL.lossless = false; lossy.output.formats.jpegXL.quality = 50; lossy.output.formats.jpegXL.effort = 3
        let a = await convert([input], lossy), b = await convert([input], recipe(format: .jpegXL, folder: dir.appendingPathComponent("ll")))
        XCTAssertEqual(a.converted, 1); XCTAssertLessThan(a.outputBytes, b.outputBytes)
        let px = Fixture.pixels(a.results[0].outputs[0]).at(20, 280)
        XCTAssertGreaterThan(px[0], 200); XCTAssertLessThan(px[1], 60)
    }
    func testWebPAndJPEGXLKeepMetadataAndProfile() async {
        let dir = Fixture.tempDir()
        let jpg = Fixture.jpegWithMetadata(in: dir)
        let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
        let wide = Fixture.write([Fixture.image().copy(colorSpace: p3)!], to: dir.appendingPathComponent("wide.png"), type: "public.png")
        for f in [OutputFormat.webp, .jpegXL] {
            let s = await convert([jpg, wide], recipe(format: f, folder: dir.appendingPathComponent("out-\(f.rawValue)")))
            XCTAssertEqual(s.converted, 2, "\(f) \(s.results.map { "\($0.status)" })")
            guard s.converted == 2 else { continue }
            let out = s.results[0].outputs[0]
            let props = Fixture.properties(out)
            let exif = props["{Exif}"] as? [String: Any], tiff = props["{TIFF}"] as? [String: Any]
            XCTAssertEqual(exif?["DateTimeOriginal"] as? String, "2020:01:02 03:04:05", "\(f): EXIF")
            XCTAssertEqual(tiff?["Make"] as? String, "MakerX", "\(f): EXIF")
            let src = CGImageSourceCreateWithURL(out as CFURL, nil)!
            let md = CGImageSourceCopyMetadataAtIndex(src, 0, nil)
            let xmp = md.flatMap { CGImageMetadataCreateXMPData($0, nil) as Data? }.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            XCTAssertTrue(xmp.contains("alpha") && xmp.contains("beta"), "\(f): IPTC keywords")
            let profile = Fixture.properties(s.results[1].outputs[0])["ProfileName"] as? String ?? ""
            XCTAssertTrue(profile.contains("P3"), "\(f): profile kept, read \(profile)")
        }
    }
    func testAnimatedWebPAndJPEGXL() async {
        let dir = Fixture.tempDir()
        let frames = [Fixture.image(), Fixture.image(width: 160, height: 120, border: 20), Fixture.image(width: 160, height: 120, border: 40)]
        let gif = Fixture.write(frames, to: dir.appendingPathComponent("anim.gif"), type: "com.compuserve.gif",
                                frameProperties: [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.2]],
                                fileProperties: [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]])
        let webp = await convert([gif], recipe(format: .webp, folder: dir.appendingPathComponent("webp")))
        guard let w = webp.results.first?.outputs.first else { return XCTFail("no WebP output") }
        XCTAssertEqual(Fixture.frameCount(w), 3)
        let ws = CGImageSourceCreateWithURL(w as CFURL, nil)!
        let wp = (CGImageSourceCopyPropertiesAtIndex(ws, 1, nil) as? [String: Any])?["{WebP}"] as? [String: Any]
        XCTAssertEqual((wp?["UnclampedDelayTime"] ?? wp?["DelayTime"]) as? Double ?? 0, 0.2, accuracy: 0.011)
        let jxl = await convert([gif], recipe(format: .jpegXL, folder: dir.appendingPathComponent("jxl")))
        guard let j = jxl.results.first?.outputs.first else { return XCTFail("no JPEG XL output") }
        XCTAssertEqual(JXLProbe.frameCount(j), 3)
    }
    func testSameAsSource() async {
        let dir = Fixture.tempDir()
        let s = await convert([Fixture.png(in: dir)], recipe(format: .sameAsSource, folder: dir.appendingPathComponent("out")))
        XCTAssertEqual(s.results.first?.outputs.first?.pathExtension, "png")
        XCTAssertEqual(OutputFormat.resolved(.sameAsSource, sourceType: "com.canon.cr2-raw-image"), .jpeg)
    }
    func testAnimatedGIFKeepsFrames() async {
        let dir = Fixture.tempDir()
        let frames = [Fixture.image(), Fixture.image(width: 160, height: 120, border: 20), Fixture.image(width: 160, height: 120, border: 40)]
        let gif = Fixture.write(frames, to: dir.appendingPathComponent("anim.gif"), type: "com.compuserve.gif",
                                frameProperties: [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.2]],
                                fileProperties: [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]])
        let s = await convert([gif], recipe([ActionStep(.grayscale)], format: .gif, folder: dir.appendingPathComponent("out")))
        guard let out = s.results.first?.outputs.first else { return XCTFail("no output") }
        XCTAssertEqual(Fixture.frameCount(out), 3)
        let src = CGImageSourceCreateWithURL(out as CFURL, nil)!
        let f1 = CGImageSourceCopyPropertiesAtIndex(src, 1, nil) as? [String: Any]
        let delay = (f1?["{GIF}"] as? [String: Any])?["DelayTime"] as? Double
        XCTAssertEqual(delay ?? 0, 0.2, accuracy: 0.011)
    }
    func testMultipageTIFF() async {
        let dir = Fixture.tempDir()
        let tif = Fixture.write([Fixture.image(), Fixture.image(border: 30)], to: dir.appendingPathComponent("pages.tif"), type: "public.tiff")
        let s = await convert([tif], recipe(format: .tiff, folder: dir.appendingPathComponent("out")))
        XCTAssertEqual(Fixture.frameCount(s.results[0].outputs[0]), 2)
        var single = recipe(format: .tiff, folder: dir.appendingPathComponent("one")); single.output.keepAnimation = false
        let s2 = await convert([tif], single)
        XCTAssertEqual(Fixture.frameCount(s2.results[0].outputs[0]), 1)
    }
    func testFlattenForJPEG() async {
        let dir = Fixture.tempDir()
        let s = await convert([Fixture.png(in: dir, border: 10, alpha: true)], recipe(format: .jpeg, folder: dir.appendingPathComponent("out")))
        let px = Fixture.pixels(s.results[0].outputs[0]).at(2, 2)
        XCTAssertGreaterThan(px[0], 240)
    }
}

/// Rules of the batch: names, existing files, originals, errors, cancellation, presets.
final class BatchBehaviourTests: XCTestCase {
    func testFileNamePattern() {
        let ctx = FileContext(url: URL(fileURLWithPath: "/tmp/Foto/IMG 1.HEIC"), index: 4, sourceSize: CGSize(width: 4000, height: 3000),
                              batchDate: Date(timeIntervalSince1970: 0))
        let namer = FileNamer(counterStart: 1)
        XCTAssertEqual(namer.fileName(pattern: "{name}_###_{width}x{height}", file: ctx, outputSize: .zero, ext: "jpg", letterCase: .unchanged),
                       "IMG 1_005_4000x3000.jpg")
        XCTAssertEqual(namer.fileName(pattern: "{folder}/{name}", file: ctx, outputSize: .zero, ext: "jpg", letterCase: .allLowercase),
                       "foto-img 1.jpg")
        XCTAssertEqual(namer.fileName(pattern: "a\\#{{b", file: ctx, outputSize: .zero, ext: "png", letterCase: .extensionUppercase), "a#{b.PNG")
    }

    func testRenameOnConflictAndSkip() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        let out = dir.appendingPathComponent("out")
        let first = await convert([input], recipe(folder: out))
        XCTAssertEqual(first.converted, 1)
        let second = await convert([input], recipe(folder: out))
        XCTAssertEqual(second.results[0].outputs.first?.lastPathComponent, "sample_1.png")
        var skip = recipe(folder: out); skip.output.conflictPolicy = .skip
        let third = await convert([input], skip)
        XCTAssertEqual(third.skipped, 1)
    }

    func testAskPolicyUsesHandler() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        let out = dir.appendingPathComponent("out")
        _ = await convert([input], recipe(folder: out))
        var ask = recipe(folder: out); ask.output.conflictPolicy = .ask
        let s = await convert([input], ask, conflictHandler: { _ in ConflictDecision(.replace) })
        XCTAssertEqual(s.results[0].outputs.first?.lastPathComponent, "sample.png")
        XCTAssertEqual(s.converted, 1)
    }

    func testOriginalsAreNeverOverwrittenByDefault() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        let before = try? Data(contentsOf: input)
        var r = recipe([ActionStep(.invert)], folder: dir)
        r.output.destination = .sourceFolder
        r.output.conflictPolicy = .replace
        let s = await convert([input], r)
        XCTAssertEqual(try? Data(contentsOf: input), before)
        XCTAssertEqual(s.results[0].outputs.first?.lastPathComponent, "sample_1.png")
        // With the explicit choice, the original is replaced.
        r.output.allowOverwritingOriginals = true
        let s2 = await convert([input], r)
        XCTAssertEqual(s2.results[0].outputs.first?.lastPathComponent, "sample.png")
        XCTAssertNotEqual(try? Data(contentsOf: input), before)
    }

    func testErrorDoesNotStopBatch() async {
        let dir = Fixture.tempDir()
        let bad = dir.appendingPathComponent("broken.png")
        try? Data("not an image".utf8).write(to: bad)
        let urls = [Fixture.png(in: dir, name: "a"), bad, Fixture.png(in: dir, name: "b")]
        let s = await convert(urls, recipe(folder: dir.appendingPathComponent("out")))
        XCTAssertEqual(s.converted, 2)
        XCTAssertEqual(s.failed, 1)
        if case .failed = s.results[1].status {} else { XCTFail("the broken file had to fail") }
    }

    func testDefaultSubfolderDestination() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        // The default writes to ~/Desktop/NamiConvert: check the setting without touching the real Desktop.
        let defaults = OutputSettings()
        XCTAssertEqual(defaults.destination, .folder)
        XCTAssertEqual(defaults.folderPath, "~/Desktop/NamiConvert")
        XCTAssertEqual(defaults.conflictPolicy, .rename)
        XCTAssertFalse(defaults.allowOverwritingOriginals)
        var r = Recipe(); r.output.format = .png; r.output.destination = .subfolder
        let s = await convert([input], r)
        XCTAssertEqual(s.results[0].outputs.first?.deletingLastPathComponent().lastPathComponent, "NamiConvert")
        XCTAssertEqual(s.results[0].outputs.first?.deletingLastPathComponent().deletingLastPathComponent().standardizedFileURL, dir.standardizedFileURL)
    }

    func testKeepFolderStructure() async {
        let dir = Fixture.tempDir()
        let a = dir.appendingPathComponent("x/one", isDirectory: true), b = dir.appendingPathComponent("x/two", isDirectory: true)
        try? FileManager.default.createDirectory(at: a, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: b, withIntermediateDirectories: true)
        let out = dir.appendingPathComponent("out")
        var r = recipe(folder: out); r.output.keepFolderStructure = true
        let s = await convert([Fixture.png(in: a), Fixture.png(in: b)], r)
        XCTAssertEqual(Set(s.results.compactMap { $0.outputs.first?.deletingLastPathComponent().lastPathComponent }), ["one", "two"])
    }

    func testCancellationStopsNewFiles() async {
        let dir = Fixture.tempDir()
        let urls = (0..<12).map { Fixture.png(in: dir, name: "f\($0)", width: 800, height: 600) }
        let converter = NamiConverter(options: .init(maxConcurrentFiles: 1))
        let r = recipe([ActionStep(.gaussianBlur, params: ["radius": .number(20)])], folder: dir.appendingPathComponent("out"))
        let task = Task { await converter.run(urls, recipe: r) }
        try? await Task.sleep(nanoseconds: 50_000_000)
        task.cancel()
        let s = await task.value
        XCTAssertTrue(s.cancelled)
        XCTAssertLessThan(s.converted, 12)
    }

    /// A file that waits for memory has not started, and one that has started is finished.
    func testStoppedBatchFinishesTheFilesThatStarted() async {
        let dir = Fixture.tempDir()
        let urls = (0..<8).map { Fixture.png(in: dir, name: "g\($0)", width: 1600, height: 1200) }
        let steps = (0..<6).map { _ in ActionStep(.gaussianBlur, params: ["radius": .number(20)]) }
        // The budget holds one file: the others wait for it.
        let converter = NamiConverter(options: .init(maxConcurrentFiles: 4, memoryBudget: 1))
        let events = EventLog()
        let task = Task { await converter.run(urls, recipe: recipe(steps, folder: dir.appendingPathComponent("out")), onEvent: { events.add($0) }) }
        events.onStart = { task.cancel() }
        let s = await task.value
        XCTAssertTrue(s.cancelled)
        XCTAssertFalse(events.started.isEmpty)
        XCTAssertLessThan(events.started.count, 4)
        XCTAssertEqual(Set(s.results.filter { $0.status == .converted }.map(\.index)), events.started)
    }

    private final class EventLog: @unchecked Sendable {
        private let lock = NSLock()
        private var indices: Set<Int> = []
        private var start: (() -> Void)?
        var started: Set<Int> { lock.withLock { indices } }
        /// Called when a file starts, also for one that has started already.
        var onStart: (() -> Void)? {
            get { lock.withLock { start } }
            set { lock.withLock { start = newValue }; if !started.isEmpty { newValue?() } }
        }
        func add(_ event: ConversionEvent) {
            guard case .fileStarted(let index, _) = event else { return }
            lock.withLock { _ = indices.insert(index) }
            onStart?()
        }
    }

    func testEventsReportEachFile() async {
        let dir = Fixture.tempDir()
        let urls = (0..<3).map { Fixture.png(in: dir, name: "e\($0)") }
        var finished = 0, started = 0
        for await e in NamiConverter().events(urls, recipe: recipe(folder: dir.appendingPathComponent("out"))) {
            switch e {
            case .fileStarted: started += 1
            case .fileFinished: finished += 1
            default: break
            }
        }
        XCTAssertEqual(started, 3); XCTAssertEqual(finished, 3)
    }

    func testPresetRoundTrip() throws {
        var r = Recipe(name: "Web", actions: [ActionStep(.resize, params: ["mode": .text("longestSide"), "width": .number(2048)]),
                                              ActionStep(.text, params: ["color": .color(RGBAColor(red: 1, green: 0.5, blue: 0))])])
        r.output.format = .webp
        r.output.formats.webp.quality = 70
        let data = try r.jsonData()
        let back = try Recipe(jsonData: data)
        XCTAssertEqual(try back.jsonData(), data)
        XCTAssertEqual(back.actions.map(\.id), r.actions.map(\.id))
        // A minimal preset takes the default values.
        let minimal = try Recipe(jsonData: Data(#"{"actions":[{"kind":"resize"}]}"#.utf8))
        XCTAssertEqual(minimal.actions[0].number("width"), 1920)
        XCTAssertEqual(minimal.output.conflictPolicy, .rename)
        XCTAssertThrowsError(try Recipe(jsonData: Data(#"{"version": 99}"#.utf8)))
    }

    func testResizeMath() {
        let s = CGSize(width: 4000, height: 3000)
        func t(_ mode: String, _ w: Double, _ h: Double, unit: String = "pixels", mp: Double = 2) -> CGSize? {
            ResizeMath.targetSize(source: s, mode: mode, unit: unit, width: w, height: h, megapixels: mp,
                                  keepRatio: true, followOrientation: false, dpi: 72)
        }
        XCTAssertEqual(t("fit", 1920, 1080), CGSize(width: 1440, height: 1080))
        XCTAssertEqual(t("fill", 1920, 1080), CGSize(width: 1920, height: 1440))
        XCTAssertEqual(t("longestSide", 1000, 0), CGSize(width: 1000, height: 750))
        XCTAssertEqual(t("shortestSide", 1000, 0), CGSize(width: 1333, height: 1000))
        XCTAssertEqual(t("width", 800, 0), CGSize(width: 800, height: 600))
        XCTAssertEqual(t("height", 0, 300), CGSize(width: 400, height: 300))
        XCTAssertEqual(t("fit", 50, 50, unit: "percent"), CGSize(width: 2000, height: 1500))
        XCTAssertEqual(t("megapixels", 0, 0, mp: 3), CGSize(width: 2000, height: 1500))
        XCTAssertFalse(ResizeMath.shouldResize(source: s, target: CGSize(width: 5000, height: 4000), scaling: "reduceOnly"))
    }

    func testMetadataPolicyAndProfile() async {
        let dir = Fixture.tempDir()
        let input = Fixture.jpegWithMetadata(in: dir)
        var r = recipe(format: .jpeg, folder: dir.appendingPathComponent("keep"))
        let kept = await convert([input], r)
        let p = Fixture.properties(kept.results[0].outputs[0])
        XCTAssertEqual((p["{TIFF}"] as? [String: Any])?["Make"] as? String, "MakerX")
        XCTAssertTrue((p["ProfileName"] as? String ?? "").contains("sRGB"))
        r.output.metadata = MetadataPolicy(keepEXIF: false, keepIPTC: false, keepXMP: false)
        r.output.folderPath = dir.appendingPathComponent("strip").path
        let stripped = await convert([input], r)
        let q = Fixture.properties(stripped.results[0].outputs[0])
        XCTAssertNil((q["{TIFF}"] as? [String: Any])?["Make"])
        XCTAssertNil(q["{IPTC}"])
    }

    func testColorProfilePolicies() async {
        let dir = Fixture.tempDir()
        // Original in Display P3.
        let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
        let p3Image = Fixture.image().copy(colorSpace: p3)!
        let input = Fixture.write([p3Image], to: dir.appendingPathComponent("p3.png"), type: "public.png")
        func run(_ policy: ColorProfilePolicy) async -> (Data, [String: Any]) {
            var r = recipe(format: .jpeg, folder: dir.appendingPathComponent(policy.rawValue))
            r.output.colorProfile = policy
            let s = await convert([input], r)
            let url = s.results[0].outputs[0]
            return ((try? Data(contentsOf: url)) ?? Data(), Fixture.properties(url))
        }
        let marker = Data("ICC_PROFILE".utf8)
        let keep = await run(.keep)
        XCTAssertNotNil(keep.0.range(of: marker))
        XCTAssertTrue((keep.1["ProfileName"] as? String ?? "").contains("P3"))
        let srgb = await run(.convertToSRGB)
        XCTAssertTrue((srgb.1["ProfileName"] as? String ?? "").contains("sRGB"))
        let removed = await run(.remove)
        XCTAssertNil(removed.0.range(of: marker))
    }

    func testAutoOrientOnLoad() async {
        let dir = Fixture.tempDir()
        let s = await convert([Fixture.jpegWithMetadata(in: dir, orientation: 6)], recipe(format: .png, folder: dir.appendingPathComponent("o")))
        let p = Fixture.pixels(s.results[0].outputs[0])
        XCTAssertEqual([p.width, p.height], [120, 160])
    }

    func testEveryActionHasDefaults() {
        XCTAssertEqual(ActionKind.allCases.count, 70)
        for k in ActionKind.allCases { for spec in k.paramSpecs { XCTAssertNotNil(k.defaultParams[spec.key], "\(k) \(spec.key)") } }
    }
}
