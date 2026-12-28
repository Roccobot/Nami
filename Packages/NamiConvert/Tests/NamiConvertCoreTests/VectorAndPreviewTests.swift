import XCTest
import CoreGraphics
import ImageIO
@testable import NamiConvertCore

/// Vector originals, the pictures of the window and the names known before the work.
final class VectorAndPreviewTests: XCTestCase {
    /// A drawing of 200 × 100 points: a red box on the left half, nothing on the right half.
    private func svg(in dir: URL, name: String = "drawing") -> URL {
        let url = dir.appendingPathComponent("\(name).svg")
        let text = """
        <svg xmlns="http://www.w3.org/2000/svg" width="200" height="100" viewBox="0 0 200 100">
        <rect x="0" y="0" width="100" height="100" fill="#ff0000"/>
        </svg>
        """
        try! Data(text.utf8).write(to: url)
        return url
    }

    /// Collects the events of a batch from the threads of the converter.
    private final class Events: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [ConversionEvent] = []
        func add(_ event: ConversionEvent) { lock.lock(); list.append(event); lock.unlock() }
        var all: [ConversionEvent] { lock.lock(); defer { lock.unlock() }; return list }
    }

    /// The sides a drawing was asked at, from the threads of the converter.
    private final class Sides: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [Int?] = []
        func add(_ side: Int?) { lock.lock(); list.append(side); lock.unlock() }
        var all: [Int?] { lock.lock(); defer { lock.unlock() }; return list }
    }

    // MARK: Vector originals

    func testAVectorFileEntersAt2048PixelsWithItsTransparency() async {
        let dir = Fixture.tempDir()
        let input = svg(in: dir)
        let s = await convert([input], recipe(format: .sameAsSource, folder: dir.appendingPathComponent("out")))
        guard let out = s.results.first?.outputs.first else { return XCTFail("\(String(describing: s.results.first?.status))") }
        // A vector file has no format to keep: it becomes a PNG.
        XCTAssertEqual(out.lastPathComponent, "drawing.png")
        let p = Fixture.pixels(out)
        XCTAssertEqual([p.width, p.height], [VectorImages.inputLongestSide, VectorImages.inputLongestSide / 2])
        XCTAssertEqual(p.at(500, 500), [255, 0, 0, 255])
        XCTAssertEqual(p.at(1_500, 500)[3], 0)
        let space = CGImageSourceCreateWithURL(out as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }?.colorSpace
        XCTAssertEqual(space.map(ColorSpaces.isSRGB), true)
    }

    func testAVectorFileGoesThroughTheChainAndTheFormats() async {
        let dir = Fixture.tempDir()
        let input = svg(in: dir)
        // Without transparency the empty half takes the ground color.
        let jpeg = await convert([input], recipe(format: .jpeg, folder: dir.appendingPathComponent("jpeg")))
        guard let photo = jpeg.results.first?.outputs.first else { return XCTFail("\(String(describing: jpeg.results.first?.status))") }
        let flat = Fixture.pixels(photo)
        XCTAssertEqual(flat.width, VectorImages.inputLongestSide)
        for c in flat.at(1_500, 500).prefix(3) { XCTAssertGreaterThan(c, 245) }
        XCTAssertGreaterThan(flat.at(500, 500)[0], 230)
        XCTAssertLessThan(flat.at(500, 500)[1], 40)
        // The resize of the conversion works on the drawing.
        var small = recipe(folder: dir.appendingPathComponent("small"))
        small.resize = ActionStep(.resize, params: ["mode": .text("longestSide"), "width": .number(400)])
        let s = await convert([input], small)
        guard let out = s.results.first?.outputs.first else { return XCTFail("\(String(describing: s.results.first?.status))") }
        let p = Fixture.pixels(out)
        XCTAssertEqual([p.width, p.height], [400, 200])
    }

    func testTheAppCanDrawTheVectorFilesItself() async {
        let dir = Fixture.tempDir()
        let input = svg(in: dir)
        let wanted = Sides()
        let converter = NamiConverter(options: .init(vectorRasterizer: { _, side in
            wanted.add(side)
            return Fixture.image(width: 64, height: 32)
        }))
        let s = await convert([input], recipe(folder: dir.appendingPathComponent("out")), converter: converter)
        guard let out = s.results.first?.outputs.first else { return XCTFail("\(String(describing: s.results.first?.status))") }
        let p = Fixture.pixels(out)
        XCTAssertEqual([p.width, p.height], [64, 32])
        XCTAssertEqual(wanted.all, [VectorImages.inputLongestSide])
        // A drawing that can't be made is a file that can't be read.
        let none = NamiConverter(options: .init(vectorRasterizer: { _, _ in nil }))
        let failed = await convert([input], recipe(folder: dir.appendingPathComponent("none")), converter: none)
        XCTAssertEqual(failed.results.first?.status, .failed(NamiConvertError.unreadableImage.localizedDescription))
    }

    func testSizesOfAVectorDrawing() {
        func size(_ w: CGFloat, _ h: CGFloat, _ side: Int?) -> [Int] {
            let s = VectorImages.pixelSize(for: CGSize(width: w, height: h), longestSide: side)
            return [s.width, s.height]
        }
        XCTAssertEqual(size(200, 100, 2_048), [2_048, 1_024])
        XCTAssertEqual(size(100, 200, 2_048), [1_024, 2_048])
        XCTAssertEqual(size(200, 100, nil), [200, 100])
        XCTAssertEqual(size(10_000, 1, 2_048), [2_048, 1])
        XCTAssertEqual(size(40_000, 20_000, nil), [16_384, 8_192])
        XCTAssertEqual(size(200, 100, 1_000_000), [16_384, 8_192])
        XCTAssertTrue(VectorImages.handles(URL(fileURLWithPath: "/a/b.SVG")))
        XCTAssertFalse(VectorImages.handles(URL(fileURLWithPath: "/a/b.png")))
    }

    func testAVectorFileAsWatermarkAndAsMask() async {
        let dir = Fixture.tempDir()
        let mark = svg(in: dir, name: "mark")
        let stretch = ActionStep(.watermark, params: ["path": .text(mark.path), "opacity": .number(100), "sizing": .text("stretch")])
        guard let marked = await apply(stretch, source: { Fixture.png(in: $0, width: 200, height: 100) }) else { return }
        XCTAssertEqual(marked.after.at(50, 50), [255, 0, 0, 255])
        // Where the drawing is empty the picture shows through.
        XCTAssertEqual(marked.after.at(150, 50), marked.before.at(150, 50))
        // A path from the home folder is read as well.
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if mark.path.hasPrefix(home + "/") {
            let short = ActionStep(.watermark, params: ["path": .text("~" + mark.path.dropFirst(home.count)), "sizing": .text("stretch")])
            let result = await apply(short)
            XCTAssertNotNil(result)
        }
        let mask = ActionStep(.mask, params: ["shape": .text("file"), "path": .text(mark.path), "feather": .number(0)])
        guard let masked = await apply(mask, source: { Fixture.png(in: $0, width: 200, height: 100) }) else { return }
        XCTAssertTrue(masked.after.differs(from: masked.before))
        // A file that is not there is said by name.
        let missing = ActionStep(.watermark, params: ["path": .text(dir.appendingPathComponent("no.svg").path)])
        let s = await convert([Fixture.png(in: dir)], recipe([missing], folder: dir.appendingPathComponent("out")))
        XCTAssertEqual(s.failed, 1)
    }

    // MARK: Progress of a file

    func testEveryFileReportsItsProgress() async {
        let dir = Fixture.tempDir()
        let inputs = [Fixture.png(in: dir, name: "a"), Fixture.png(in: dir, name: "b"), svg(in: dir, name: "c")]
        let events = Events()
        let s = await NamiConverter().run(inputs, recipe: recipe(format: .jpeg, folder: dir.appendingPathComponent("out")),
                                          onEvent: { events.add($0) })
        XCTAssertEqual(s.converted, 3)
        var fractions: [Int: [Double]] = [:]
        var started = Set<Int>(), finished = Set<Int>()
        for event in events.all {
            switch event {
            case .fileStarted(let index, _): started.insert(index)
            case .fileProgress(let index, let fraction):
                XCTAssertTrue(started.contains(index), "progress before the start of file \(index)")
                XCTAssertFalse(finished.contains(index), "progress after the end of file \(index)")
                fractions[index, default: []].append(fraction)
            case .fileFinished(let result): finished.insert(result.index)
            default: break
            }
        }
        for index in 0..<3 {
            let list = fractions[index] ?? []
            XCTAssertGreaterThanOrEqual(list.count, 2, "file \(index)")
            XCTAssertEqual(list, list.sorted(), "file \(index)")
            for f in list { XCTAssertTrue(f > 0 && f <= 1, "file \(index): \(f)") }
        }
    }

    func testAFileWithFramesReportsEachOfThem() async {
        let dir = Fixture.tempDir()
        let frames = (0..<5).map { Fixture.image(width: 40 + $0, height: 30) }
        let gif = Fixture.write(frames, to: dir.appendingPathComponent("anim.gif"), type: "com.compuserve.gif")
        let events = Events()
        let s = await NamiConverter().run([gif], recipe: recipe(format: .gif, folder: dir.appendingPathComponent("out")),
                                          onEvent: { events.add($0) })
        XCTAssertEqual(s.converted, 1)
        let fractions = events.all.compactMap { event -> Double? in
            if case .fileProgress(_, let f) = event { return f }
            return nil
        }
        XCTAssertGreaterThanOrEqual(fractions.count, 5)
        XCTAssertEqual(fractions, fractions.sorted())
    }

    // MARK: Pictures of the window

    func testThePictureOfTheOriginalIsStraightAndSmall() throws {
        let dir = Fixture.tempDir()
        // Stored 160 × 120, to be shown turned: 120 × 160.
        let photo = Fixture.jpegWithMetadata(in: dir, orientation: 6)
        let picture = try NamiConverter().originalPreview(of: photo, maxSide: 80)
        XCTAssertEqual(picture.pixelSize, CGSize(width: 120, height: 160))
        XCTAssertEqual([picture.image.width, picture.image.height], [60, 80])
        let drawing = try NamiConverter().originalPreview(of: svg(in: dir), maxSide: 500)
        XCTAssertEqual(drawing.pixelSize, CGSize(width: 2_048, height: 1_024))
        XCTAssertEqual(drawing.image.width, 500)
        XCTAssertThrowsError(try NamiConverter().originalPreview(of: dir.appendingPathComponent("missing.png"), maxSide: 100))
    }

    func testThePictureOfTheResultFollowsTheRecipeAndWritesNothing() throws {
        let dir = Fixture.tempDir()
        // A picture with an empty frame of 20 pixels around it.
        let input = Fixture.png(in: dir, width: 400, height: 200, border: 20, alpha: true)
        let out = dir.appendingPathComponent("out")
        var r = recipe([ActionStep(.rotate, params: ["angle": .number(90)])], format: .jpeg, folder: out)
        r.resize = ActionStep(.resize, params: ["mode": .text("longestSide"), "width": .number(200)])
        let converter = NamiConverter()
        let picture = try converter.resultPreview(of: input, recipe: r, maxSide: 1_000)
        // Resized to 200 × 100, then turned.
        XCTAssertEqual(picture.pixelSize, CGSize(width: 100, height: 200))
        XCTAssertEqual([picture.image.width, picture.image.height], [100, 200])
        // A format without transparency shows its ground color.
        let p = Fixture.pixels(picture.image)
        XCTAssertEqual(p.at(1, 1), [255, 255, 255, 255])
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.path))
        // The size asked is a limit, and the size of the file stays the one of the conversion.
        let small = try converter.resultPreview(of: input, recipe: r, maxSide: 50)
        XCTAssertEqual(small.pixelSize, CGSize(width: 100, height: 200))
        XCTAssertEqual([small.image.width, small.image.height], [25, 50])
        // With the chain off only the resize is shown; with both off, the original.
        r.actionsEnabled = false
        XCTAssertEqual(try converter.resultPreview(of: input, recipe: r, maxSide: 1_000).pixelSize, CGSize(width: 200, height: 100))
        r.resize.isEnabled = false
        XCTAssertEqual(try converter.resultPreview(of: input, recipe: r, maxSide: 1_000).pixelSize, CGSize(width: 400, height: 200))
        // PNG keeps the transparency.
        r.output.format = .png
        let clear = Fixture.pixels(try converter.resultPreview(of: input, recipe: r, maxSide: 1_000).image)
        XCTAssertEqual(clear.at(399, 199)[3], 0)
        // The picture is the one the conversion writes.
        r.output.format = .png
        r.actionsEnabled = true
        r.resize.isEnabled = true
        let shown = Fixture.pixels(try converter.resultPreview(of: input, recipe: r, maxSide: 1_000).image)
        let final = r
        let s = waitFor { await converter.run([input], recipe: final) }
        guard let written = s.results.first?.outputs.first else { return XCTFail("\(String(describing: s.results.first?.status))") }
        XCTAssertFalse(shown.differs(from: Fixture.pixels(written)))
    }

    /// Runs a piece of asynchronous work from a test that is not asynchronous.
    private func waitFor<T: Sendable>(_ work: @escaping @Sendable () async -> T) -> T {
        let done = expectation(description: "work")
        let box = Box<T>()
        Task { box.value = await work(); done.fulfill() }
        wait(for: [done], timeout: 60)
        return box.value!
    }

    private final class Box<T>: @unchecked Sendable { var value: T? }

    // MARK: Names known before the work

    func testTheNamesAndFoldersAreKnownBeforeTheWork() {
        let dir = Fixture.tempDir()
        let a = Fixture.png(in: dir, name: "a", width: 40, height: 30)
        let b = Fixture.jpegWithMetadata(in: dir, name: "b")
        let c = svg(in: dir, name: "c")
        let out = dir.appendingPathComponent("out", isDirectory: true)
        var r = recipe(format: .webp, folder: out)
        r.output.filenamePattern = "{name}_##"
        let converter = NamiConverter()
        let plan = converter.plannedOutputs([a, b, c], recipe: r)
        XCTAssertEqual(plan.map(\.source), [a, b, c])
        XCTAssertEqual(plan.map(\.name), ["a_01.webp", "b_02.webp", "c_03.webp"])
        XCTAssertEqual(plan.map { $0.folder?.standardizedFileURL.path }, Array(repeating: out.standardizedFileURL.path, count: 3))
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.path))
        // The format of the originals: each keeps its own, a vector file becomes a PNG.
        r.output.format = .sameAsSource
        r.output.filenamePattern = "{name}"
        XCTAssertEqual(converter.plannedOutputs([a, b, c], recipe: r).map(\.name), ["a.png", "b.jpg", "c.png"])
        // The size of the original is read from the file; the size of the result is not known yet.
        r.output.filenamePattern = "{name}_{width}x{height}_{outwidth}"
        XCTAssertEqual(converter.plannedOutputs([a], recipe: r).map(\.name), ["a_40x30_?.png"])
        // Next to the originals.
        r.output.destination = .sourceFolder
        r.output.filenamePattern = "{name}_new"
        XCTAssertEqual(converter.plannedOutputs([a], recipe: r).first?.folder?.standardizedFileURL.path, dir.standardizedFileURL.path)
        // A stop asked before a file ends the list there.
        var asked = 0
        let stopped = converter.plannedOutputs([a, b, c], recipe: r, isCancelled: { asked += 1; return asked > 2 })
        XCTAssertEqual(stopped.count, 2)
        XCTAssertEqual(converter.plannedOutputs([], recipe: r), [])
    }

    func testThePlannedNamesAreTheNamesWritten() async {
        let dir = Fixture.tempDir()
        let inputs = [Fixture.png(in: dir, name: "one"), Fixture.jpegWithMetadata(in: dir, name: "two"), svg(in: dir, name: "three")]
        var r = recipe(format: .jpeg, folder: dir.appendingPathComponent("out"))
        r.output.filenamePattern = "###_{name}_{width}"
        r.output.letterCase = .allUppercase
        let plan = NamiConverter().plannedOutputs(inputs, recipe: r)
        let s = await convert(inputs, r)
        XCTAssertEqual(s.converted, 3)
        XCTAssertEqual(plan.map(\.name), s.results.sorted { $0.index < $1.index }.map { $0.outputs.first?.lastPathComponent ?? "" })
    }

    func testThePiecesOfAPattern() {
        XCTAssertEqual(FileNamer.pieces(of: "{name}_{date:yyyy}-x"),
                       [.token(key: "name", body: "name"), .text("_"), .token(key: "date", body: "date:yyyy"), .text("-x")])
        // What is not a placeholder is text.
        XCTAssertEqual(FileNamer.pieces(of: "{nope}{}"), [.text("{nope}{}")])
        XCTAssertEqual(FileNamer.pieces(of: ""), [])
        XCTAssertTrue(FileNamer.readsContent("{name}_{taken}"))
        XCTAssertFalse(FileNamer.readsContent("{name}_{date}_###"))
        XCTAssertEqual(FileNamer.hidingResultSizes("{name}_{outwidth}x{outheight}"), "{name}_?x?")
        for key in FileNamer.contentTokens.union(FileNamer.resultTokens) { XCTAssertTrue(FileNamer.tokens.contains(key), key) }
    }
}
