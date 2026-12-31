import XCTest
import CoreGraphics
import ImageIO
@testable import NamiConvertCore

/// The pictures of a window made with the originals kept in memory.
final class PreviewSessionTests: XCTestCase {
    /// Counts from the threads of the previews.
    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func add() { lock.lock(); count += 1; lock.unlock() }
        var value: Int { lock.lock(); defer { lock.unlock() }; return count }
    }

    /// Largest and mean difference of a channel between two pictures of the same size.
    private func difference(_ a: Fixture.Pixels, _ b: Fixture.Pixels) -> (largest: Int, mean: Double) {
        guard a.width == b.width, a.height == b.height else { return (255, 255) }
        var largest = 0, total = 0
        a.data.withUnsafeBufferPointer { x in b.data.withUnsafeBufferPointer { y in
            for i in 0..<x.count { let d = abs(Int(x[i]) - Int(y[i])); largest = max(largest, d); total += d }
        } }
        return (largest, Double(total) / Double(max(a.data.count, 1)))
    }

    /// The same picture, but for the rounding of a value here and there: the pixels in memory are 16-bit floats.
    private func assertSame(_ a: PreviewImage, _ b: PreviewImage, _ name: String, line: UInt = #line) {
        XCTAssertEqual(a.pixelSize, b.pixelSize, name, line: line)
        let d = difference(Fixture.pixels(a.image), Fixture.pixels(b.image))
        XCTAssertLessThanOrEqual(d.largest, 4, name, line: line)
        XCTAssertLessThan(d.mean, 0.05, name, line: line)
    }

    /// The pictures on show are the true ones: for every action, the ones made from memory are the ones made
    /// from the file, whole and reduced, and the whole one is what the conversion writes.
    func testThePictureOfEveryActionIsTheOneOfTheFile() async throws {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 420, height: 300, border: 24, alpha: true)
        let mark = Fixture.png(in: dir, name: "mark", width: 60, height: 40)
        let converter = NamiConverter()
        let session = PreviewSession(converter: converter)
        var recipes: [(name: String, recipe: Recipe)] = [("nothing", Recipe())]
        for kind in ActionKind.allCases where !kind.isMetadataOnly {
            var step = ActionStep(kind)
            if step.params["path"] != nil { step.params["path"] = .text(mark.path) }
            // A profile to assign or to convert to is a file: the default one is sRGB.
            if kind == .assignProfile || kind == .convertProfile { step.params["path"] = .text("") }
            recipes.append((kind.rawValue, Recipe(actions: [step])))
        }
        let resize = ActionStep(.resize, params: ["mode": .text("width"), "width": .number(333)])
        let watermark = ActionStep(.watermark, params: ["path": .text(mark.path)])
        let chain = [ActionStep(.exposure, params: ["stops": .number(0.4)]), ActionStep(.vibrance), ActionStep(.unsharpMask), ActionStep(.addBorder), ActionStep(.text)]
        for isFirst in [false, true] {
            recipes.append(("chain, resize first \(isFirst)", Recipe(actions: chain, resize: resize, resizeFirst: isFirst, watermark: watermark)))
        }
        for (name, bare) in recipes {
            var r = bare
            r.output.format = .png
            r.output.destination = .folder
            r.output.folderPath = dir.appendingPathComponent("out-\(name)").path
            // A format that this action can't work with says so in the same way in both.
            let fromFile = Result { try converter.resultPreview(of: input, recipe: r, maxSide: nil) }
            let fromMemory = Result { try session.result(of: input, recipe: r, maxSide: nil) }
            guard case .success(let exact) = fromFile, case .success(let quick) = fromMemory else {
                XCTFail("\(name): \(fromFile) \(fromMemory)")
                continue
            }
            assertSame(exact, quick, name)
            assertSame(try converter.resultPreview(of: input, recipe: r, maxSide: 150), try session.result(of: input, recipe: r, maxSide: 150), "\(name), reduced")
            let s = await convert([input], r, converter: converter)
            guard let out = s.results.first?.outputs.first else { XCTFail("\(name): \(String(describing: s.results.first?.status))"); continue }
            // The grain is drawn again each time; the rest is the same picture.
            let written = difference(Fixture.pixels(exact.image), Fixture.pixels(out))
            XCTAssertLessThanOrEqual(written.largest, 1, "\(name): the picture is not the file")
        }
    }

    /// Every kind of original: 16 bits, turned, wide colors, gray, frames, several formats. The ones with less
    /// chroma than light are read by Core Image in its own way, and the pixels in memory are the ones it reads.
    func testThePictureOfEveryOriginalIsTheOneOfTheFile() async throws {
        let dir = Fixture.tempDir()
        let png = Fixture.png(in: dir, width: 800, height: 600)
        var inputs = [png, Fixture.jpegWithMetadata(in: dir, orientation: 6)]
        for format in [OutputFormat.jpeg, .avif, .heic, .webp, .jpegXL, .gif, .tiff] where format.isWritable {
            let s = await convert([png], recipe(format: format, folder: dir.appendingPathComponent(format.rawValue)))
            inputs.append(try XCTUnwrap(s.results.first?.outputs.first, "\(format): \(String(describing: s.results.first?.status))"))
        }
        // Sixteen bits per channel in Display P3, and a gray picture.
        let deep = try XCTUnwrap(CGContext(data: nil, width: 120, height: 80, bitsPerComponent: 16, bytesPerRow: 0,
                                           space: CGColorSpace(name: CGColorSpace.displayP3)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        deep.draw(Fixture.image(width: 120, height: 80), in: CGRect(x: 0, y: 0, width: 100, height: 80))
        inputs.append(Fixture.write([try XCTUnwrap(deep.makeImage())], to: dir.appendingPathComponent("deep.png"), type: "public.png"))
        let gray = try XCTUnwrap(CGContext(data: nil, width: 90, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
                                           space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        gray.draw(Fixture.image(width: 90, height: 60), in: CGRect(x: 0, y: 0, width: 90, height: 60))
        inputs.append(Fixture.write([try XCTUnwrap(gray.makeImage())], to: dir.appendingPathComponent("gray.png"), type: "public.png"))
        inputs.append(Fixture.write([Fixture.image(width: 80, height: 60), Fixture.image(width: 80, height: 60, border: 9)],
                                    to: dir.appendingPathComponent("anim.gif"), type: "com.compuserve.gif"))
        let converter = NamiConverter()
        let session = PreviewSession(converter: converter)
        for input in inputs {
            let name = input.lastPathComponent
            for r in [Recipe(), Recipe(actions: [ActionStep(.exposure, params: ["stops": .number(0.5)]), ActionStep(.addBorder)])] {
                assertSame(try converter.resultPreview(of: input, recipe: r, maxSide: nil), try session.result(of: input, recipe: r, maxSide: nil), name)
            }
            let whole = try converter.originalPreview(of: input, maxSide: nil), kept = try session.original(of: input, maxSide: nil)
            XCTAssertEqual(whole.pixelSize, kept.pixelSize, name)
            XCTAssertEqual([whole.image.width, whole.image.height], [kept.image.width, kept.image.height], name)
            XCTAssertLessThan(difference(Fixture.pixels(whole.image), Fixture.pixels(kept.image)).mean, 1, name)
        }
        XCTAssertGreaterThan(session.usedMemory, 0)
    }

    func testAnOriginalIsDecodedOnce() throws {
        let dir = Fixture.tempDir()
        let drawing = dir.appendingPathComponent("a.svg")
        try Data("<svg/>".utf8).write(to: drawing)
        let drawn = Counter()
        let converter = NamiConverter(options: .init(vectorRasterizer: { _, _ in
            drawn.add()
            Thread.sleep(forTimeInterval: 0.1)
            return Fixture.image(width: 200, height: 100)
        }))
        let session = PreviewSession(converter: converter)
        // Asked from several threads at the same time, the first one opens it and the others wait.
        let made = Counter()
        DispatchQueue.concurrentPerform(iterations: 6) { i in
            let r = Recipe(actions: [ActionStep(.exposure, params: ["stops": .number(Double(i) / 10)])])
            if (try? session.result(of: drawing, recipe: r, maxSide: 100))?.pixelSize == CGSize(width: 200, height: 100) { made.add() }
        }
        XCTAssertEqual([made.value, drawn.value], [6, 1])
        _ = try session.original(of: drawing, maxSide: 100)
        XCTAssertEqual(drawn.value, 1)
        // Written again it is another original, and the one before it is let go.
        let used = session.usedMemory
        try Data("<svg></svg>".utf8).write(to: drawing)
        _ = try session.result(of: drawing, recipe: Recipe(), maxSide: 100)
        XCTAssertEqual(drawn.value, 2)
        XCTAssertEqual(session.usedMemory, used)
        // Freed, it is opened again.
        session.removeAll()
        XCTAssertEqual(session.usedMemory, 0)
        _ = try session.result(of: drawing, recipe: Recipe(), maxSide: 100)
        XCTAssertEqual(drawn.value, 3)
        XCTAssertThrowsError(try session.result(of: dir.appendingPathComponent("missing.png"), recipe: Recipe(), maxSide: 100))
    }

    func testAFileWrittenAgainGivesItsNewPicture() throws {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, name: "a", width: 60, height: 40)
        let session = PreviewSession(converter: NamiConverter())
        XCTAssertEqual(try session.result(of: input, recipe: Recipe(), maxSide: nil).pixelSize, CGSize(width: 60, height: 40))
        _ = Fixture.png(in: dir, name: "a", width: 80, height: 50)
        XCTAssertEqual(try session.result(of: input, recipe: Recipe(), maxSide: nil).pixelSize, CGSize(width: 80, height: 50))
        // The same size on disk at another time is another file as well.
        let bytes = try Data(contentsOf: input)
        let used = session.usedMemory
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -5_000)], ofItemAtPath: input.path)
        XCTAssertEqual(try Data(contentsOf: input), bytes)
        XCTAssertEqual(try session.result(of: input, recipe: Recipe(), maxSide: nil).pixelSize, CGSize(width: 80, height: 50))
        XCTAssertEqual(session.usedMemory, used)
    }

    func testTheOriginalsStayWithinTheirMemory() throws {
        let dir = Fixture.tempDir()
        let files = (0..<4).map { Fixture.png(in: dir, name: "f\($0)", width: 200, height: 100) }
        // Room for two of them.
        let one = UInt64(200 * 100 * 8)
        let session = PreviewSession(converter: NamiConverter(), memoryLimit: one * 2 + 5_000)
        for file in files {
            _ = try session.result(of: file, recipe: Recipe(), maxSide: 100)
            XCTAssertLessThanOrEqual(session.usedMemory, session.memoryLimit)
        }
        XCTAssertGreaterThanOrEqual(session.usedMemory, one)
        // One that does not fit at all is shown and not kept.
        session.removeAll()
        let large = Fixture.png(in: dir, name: "large", width: 900, height: 700)
        let picture = try session.result(of: large, recipe: Recipe(), maxSide: 300)
        XCTAssertEqual(picture.pixelSize, CGSize(width: 900, height: 700))
        XCTAssertEqual(session.usedMemory, 0)
        XCTAssertEqual(PreviewSession(converter: NamiConverter()).memoryLimit, min(ProcessInfo.processInfo.physicalMemory / 8, 1_536 << 20))
    }

    func testAPictureNoLongerWantedStops() throws {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        let session = PreviewSession(converter: NamiConverter())
        func isCancelled(_ error: Error) -> Bool { if case .cancelled? = error as? NamiConvertError { return true }; return false }
        XCTAssertThrowsError(try session.result(of: input, recipe: Recipe(), maxSide: nil, isCancelled: { true })) { XCTAssertTrue(isCancelled($0), "\($0)") }
        XCTAssertThrowsError(try session.original(of: input, maxSide: nil, isCancelled: { true })) { XCTAssertTrue(isCancelled($0), "\($0)") }
        // Stopped before anything was opened, it left nothing.
        XCTAssertEqual(session.usedMemory, 0)
        // Asked before every action, and once more before the pixels are made.
        let actions = [ActionStep(.exposure), ActionStep(.vibrance), ActionStep(.addBorder)]
        _ = try session.result(of: input, recipe: Recipe(actions: actions), maxSide: nil)
        var asked = 0
        _ = try session.result(of: input, recipe: Recipe(actions: actions), maxSide: nil, isCancelled: { asked += 1; return false })
        XCTAssertEqual(asked, 4)
        for limit in 1...4 {
            var count = 0
            XCTAssertThrowsError(try session.result(of: input, recipe: Recipe(actions: actions), maxSide: nil, isCancelled: { count += 1; return count >= limit })) {
                XCTAssertTrue(isCancelled($0), "\($0)")
            }
            XCTAssertEqual(count, limit)
        }
    }
}
