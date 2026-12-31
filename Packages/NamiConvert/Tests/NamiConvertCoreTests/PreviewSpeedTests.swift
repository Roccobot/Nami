import XCTest
import CoreImage
import ImageIO
@testable import NamiConvertCore

/// Times of the preview, on files of 12, 24 and 48 megapixels. It runs only when `NAMI_PREVIEW_BENCH` names
/// a folder: the files are made there once, with the module, and used again.
final class PreviewSpeedTests: XCTestCase {
    private struct Sample { let name: String; let url: URL }

    /// A picture with the detail of a photograph: a ramp, some shapes and a fine grain.
    private func photo(width: Int, height: Int) -> CIImage {
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        let base = CIImage(cgImage: Fixture.image(width: 1_600, height: 1_200))
            .transformed(by: CGAffineTransform(scaleX: CGFloat(width) / 1_600, y: CGFloat(height) / 1_200))
        let grain = CIFilter(name: "CIRandomGenerator")!.outputImage!
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 1.2])
            .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0.18)])
        return grain.composited(over: base).cropped(to: rect)
    }

    private func samples(_ dir: URL) async throws -> [Sample] {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let context = CIContext()
        var list: [Sample] = []
        for (label, w, h, formats) in [("12", 4_000, 3_000, [OutputFormat.avif, .heic, .jpeg, .png, .webp]), ("24", 6_000, 4_000, [.avif]),
                                       ("48", 8_000, 6_000, [.avif, .heic, .jpeg, .png, .webp])] {
            let png = dir.appendingPathComponent("photo\(label).png")
            if !FileManager.default.fileExists(atPath: png.path) {
                try context.writePNGRepresentation(of: photo(width: w, height: h), to: png, format: .RGBA8, colorSpace: Fixture.sRGB)
            }
            for format in formats {
                let url = dir.appendingPathComponent("photo\(label).\(format.fileExtension)")
                if !FileManager.default.fileExists(atPath: url.path) {
                    let s = await convert([png], recipe(format: format, folder: dir))
                    XCTAssertEqual(s.converted, 1, "\(s.results.map(\.status))")
                }
                list.append(Sample(name: "\(format.fileExtension) \(label)", url: url))
            }
        }
        return list
    }

    func ms(_ body: () throws -> Void) rethrows -> Double {
        let t = CFAbsoluteTimeGetCurrent()
        try autoreleasepool { try body() }
        return (CFAbsoluteTimeGetCurrent() - t) * 1_000
    }

    /// The parts of the work on a picture, then the whole of it: from the file, and with the original in memory.
    func testWhereTheTimeGoes() async throws {
        guard let path = ProcessInfo.processInfo.environment["NAMI_PREVIEW_BENCH"] else { throw XCTSkip("NAMI_PREVIEW_BENCH is not set") }
        let list = try await samples(URL(fileURLWithPath: path, isDirectory: true))
        let converter = NamiConverter()
        let kit = converter.kit
        let session = PreviewSession(converter: converter)
        func chain(_ v: Double) -> Recipe {
            Recipe(actions: [ActionStep(.exposure, params: ["stops": .number(v)]), ActionStep(.vibrance), ActionStep(.unsharpMask), ActionStep(.addBorder)],
                   resize: ActionStep(.resize, params: ["mode": .text("longestSide"), "width": .number(1_920)]))
        }
        _ = try converter.resultPreview(of: list[2].url, recipe: chain(0.1), maxSide: 1_600)
        var lines = ["file        open  decode   chain  render | from the file  in memory (ms)"]
        for s in list {
            var src: SourceImage!
            let open = try ms { src = try SourceImage(url: s.url, vector: kit.vector) }
            let decode = try ms { src = try src.holdingPixels(kit) }
            XCTAssertNotNil(src.held)
            var w = try src.working(frame: src.primaryIndex, output: OutputSettings())
            let runner = ActionRunner(kit: kit, namer: FileNamer(counterStart: 1))
            let file = FileContext(url: s.url, index: 0, sourceSize: src.displaySize, metadata: src.metadata, batchDate: Date())
            let steps = try ms { try runner.run(chain(0.2).steps, on: &w, file: file) }
            let render = try ms { _ = try FileJob(kit: kit, recipe: Recipe()).render(w, format: .png) }
            let before = try ms { _ = try converter.resultPreview(of: s.url, recipe: chain(0.3), maxSide: 1_600) }
            _ = try session.result(of: s.url, recipe: chain(0.4), maxSide: 1_600)
            let after = try ms { _ = try session.result(of: s.url, recipe: chain(0.5), maxSide: 1_600) }
            let name = s.name.padding(toLength: 10, withPad: " ", startingAt: 0)
            lines.append(name + String(format: "%6.0f %7.0f %7.0f %7.0f | %13.0f %10.0f", open, decode, steps, render, before, after))
        }
        print("PREVIEW-BENCH\n" + lines.joined(separator: "\n"))
    }
}

extension PreviewSpeedTests {
    /// Time of a value changed, for each action, with the original already in memory.
    func testTheTimeOfEachAction() async throws {
        guard let path = ProcessInfo.processInfo.environment["NAMI_PREVIEW_BENCH"] else { throw XCTSkip("NAMI_PREVIEW_BENCH is not set") }
        let dir = URL(fileURLWithPath: path, isDirectory: true)
        let mark = dir.appendingPathComponent("photo12.jpg").path
        let session = PreviewSession(converter: NamiConverter())
        var lines: [String] = []
        for name in ["photo24.avif", "photo48.jpg"] {
            let url = dir.appendingPathComponent(name)
            let first = try ms { _ = try session.result(of: url, recipe: Recipe(), maxSide: 1_600) }
            var times: [(String, Double)] = [("first picture", first)]
            func measure(_ label: String, _ recipe: Recipe, side: Int? = 1_600) {
                // The third time: Core Image compiles its programs in the first one.
                var last = 0.0
                for _ in 0..<3 { last = (try? ms { _ = try session.result(of: url, recipe: recipe, maxSide: side) }) ?? -1 }
                times.append((label, last))
            }
            measure("nothing", Recipe())
            for kind in ActionKind.allCases where kind.category != .metadata {
                var step = ActionStep(kind)
                if step.params["path"] != nil { step.params["path"] = .text(mark) }
                measure(kind.rawValue, Recipe(actions: [step]))
            }
            measure("unsharp threshold", Recipe(actions: [ActionStep(.unsharpMask, params: ["threshold": .number(4)])]))
            measure("rotate 7", Recipe(actions: [ActionStep(.rotate, params: ["angle": .number(7)])]))
            measure("blur 100", Recipe(actions: [ActionStep(.gaussianBlur, params: ["radius": .number(100)])]))
            measure("erode 50", Recipe(actions: [ActionStep(.erodeDilate, params: ["radius": .number(50)])]))
            measure("five actions", Recipe(actions: [ActionStep(.exposure, params: ["stops": .number(0.4)]), ActionStep(.vibrance), ActionStep(.unsharpMask),
                                                     ActionStep(.addBorder), ActionStep(.text)],
                                           resize: ActionStep(.resize, params: ["mode": .text("longestSide"), "width": .number(1_920)])))
            measure("every pixel", Recipe(actions: [ActionStep(.vibrance)]), side: nil)
            lines.append(name + "\n" + times.sorted { $0.1 > $1.1 }.map { "  \(Int($0.1)) ms  \($0.0)" }.joined(separator: "\n"))
        }
        print("ACTION-BENCH\n" + lines.joined(separator: "\n"))
    }

    /// The pictures from memory against the ones from the file, on files as large as the ones of a camera.
    func testTheLargePicturesAreTheOnesOfTheFile() async throws {
        guard let path = ProcessInfo.processInfo.environment["NAMI_PREVIEW_BENCH"] else { throw XCTSkip("NAMI_PREVIEW_BENCH is not set") }
        let list = try await samples(URL(fileURLWithPath: path, isDirectory: true))
        let converter = NamiConverter()
        let session = PreviewSession(converter: converter)
        let chain = Recipe(actions: [ActionStep(.exposure, params: ["stops": .number(0.4)]), ActionStep(.vibrance), ActionStep(.unsharpMask), ActionStep(.addBorder)])
        var lines: [String] = []
        for s in list {
            for (name, recipe, side) in [("nothing, whole", Recipe(), nil), ("nothing, 1600", Recipe(), 1_600), ("chain, whole", chain, nil), ("chain, 1600", chain, 1_600)] as [(String, Recipe, Int?)] {
                let a = Fixture.pixels(try converter.resultPreview(of: s.url, recipe: recipe, maxSide: side).image)
                let b = Fixture.pixels(try session.result(of: s.url, recipe: recipe, maxSide: side).image)
                var counts = [Int](repeating: 0, count: 256)
                a.data.withUnsafeBufferPointer { x in b.data.withUnsafeBufferPointer { y in for i in 0..<x.count { counts[abs(Int(x[i]) - Int(y[i]))] += 1 } } }
                let largest = counts.lastIndex { $0 > 0 } ?? 0
                let over = Double(counts[2...].reduce(0, +)) / Double(a.data.count)
                lines.append("\(s.name) \(name): largest \(largest), more than 1 in \(String(format: "%.4f", 100 * over))%")
                XCTAssertLessThanOrEqual(largest, 3, "\(s.name) \(name)")
                XCTAssertLessThan(over, 0.0001, "\(s.name) \(name)")
            }
            session.removeAll()
        }
        print("EXACT-BENCH\n" + lines.joined(separator: "\n"))
    }
}
