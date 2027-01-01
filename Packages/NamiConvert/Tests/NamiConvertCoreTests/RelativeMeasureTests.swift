import XCTest
import ImageIO
@testable import NamiConvertCore

/// The measures that follow the size of the picture, the frame and the texts on it, the actions an
/// editor offers, the profile the files are written with.
final class RelativeMeasureTests: XCTestCase {
    private func flat(_ rgb: [CGFloat], width: Int, height: Int, in dir: URL, name: String = "flat") -> URL {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: Fixture.sRGB,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return Fixture.write([ctx.makeImage()!], to: dir.appendingPathComponent(name + ".png"), type: "public.png")
    }

    private func step(_ json: String) throws -> ActionStep { try JSONDecoder().decode(ActionStep.self, from: Data(json.utf8)) }

    /// The rectangle, from the top, of the pixels that differ from the color of the corner.
    private func box(_ p: Fixture.Pixels, where differs: ([Int]) -> Bool) -> (left: Int, top: Int, right: Int, bottom: Int)? {
        var l = p.width, t = p.height, r = -1, b = -1
        for y in 0..<p.height { for x in 0..<p.width where differs(p.at(x, y)) { l = min(l, x); r = max(r, x); t = min(t, y); b = max(b, y) } }
        return r < 0 ? nil : (l, t, r, b)
    }

    // MARK: Border

    func testTheBorderIsAShareOfTheLongestSide() async {
        for (w, h) in [(400, 200), (200, 400)] {
            let step = ActionStep(.addBorder, params: ["thickness": .number(4), "color": .color(.white)])
            guard let r = await apply(step, source: { self.flat([0, 0, 0], width: w, height: h, in: $0) }) else { return }
            // 4% of 400 on the four sides.
            XCTAssertEqual([r.after.width, r.after.height], [w + 32, h + 32])
            XCTAssertEqual(r.after.at(0, 0), [255, 255, 255, 255])
            XCTAssertEqual(r.after.at(w / 2 + 16, h / 2 + 16), [0, 0, 0, 255])
        }
        // Without enlarging the canvas it covers the edges of the picture.
        let inside = ActionStep(.addBorder, params: ["thickness": .number(5), "enlargeCanvas": .bool(false)])
        guard let r = await apply(inside, source: { self.flat([0, 0, 0], width: 400, height: 200, in: $0) }) else { return }
        XCTAssertEqual([r.after.width, r.after.height], [400, 200])
        XCTAssertEqual(r.after.at(10, 100), [255, 255, 255, 255])
        XCTAssertEqual(r.after.at(30, 100), [0, 0, 0, 255])
    }

    func testTheLineBetweenThePictureAndTheBorderIsSoft() async {
        func row(_ soft: Double) async -> [Int] {
            let step = ActionStep(.addBorder, params: ["thickness": .number(5), "color": .color(.white), "softEdge": .number(soft)])
            guard let r = await apply(step, source: { self.flat([0, 0, 0], width: 200, height: 200, in: $0) }) else { return [] }
            return (6..<14).map { r.after.at($0, 100)[0] }
        }
        // The border is 10 pixels: the picture starts at the eleventh.
        let sharp = await row(0)
        XCTAssertEqual(sharp, [255, 255, 255, 255, 0, 0, 0, 0])
        let soft = await row(0.5)
        XCTAssertEqual(soft.first, 255); XCTAssertEqual(soft.last, 0)
        XCTAssertTrue(soft[3] < 254 && soft[3] > 128, "\(soft)")
        XCTAssertTrue(soft[4] > 1 && soft[4] < 200, "\(soft)")
        XCTAssertEqual(soft, soft.sorted(by: >), "\(soft)")
        // It is the default value, for the recipes written before it too.
        XCTAssertEqual(ActionStep(.addBorder).number("softEdge"), 0.5)
    }

    func testTheEdgeOfThePictureKeepsItsColorUnderASoftLine() async {
        // A border of the color of the picture: the soft line can't be seen, nor can a dark halo.
        let gray = RGBAColor(red: 0.5, green: 0.5, blue: 0.5)
        let step = ActionStep(.addBorder, params: ["color": .color(gray), "softEdge": .number(4)])
        guard let r = await apply(step, source: { self.flat([0.5, 0.5, 0.5], width: 200, height: 100, in: $0) }) else { return }
        XCTAssertNil(box(r.after) { abs($0[0] - 128) > 2 || $0[3] != 255 })
    }

    // MARK: Actions with their measures in pixels

    func testAnActionWrittenWithPixelsKeepsThem() throws {
        XCTAssertEqual(try step(#"{"kind":"addBorder","params":{"width":12}}"#).text("unit"), "pixels")
        XCTAssertEqual(try step(#"{"kind":"roundCorners","params":{"radius":12}}"#).text("unit"), "pixels")
        XCTAssertEqual(try step(#"{"kind":"watermark","params":{"offsetX":-8,"offsetY":-8}}"#).text("unit"), "pixels")
        XCTAssertEqual(try step(#"{"kind":"canvasResize","params":{"width":100,"height":50}}"#).text("unit"), "pixels")
        let crop = try step(#"{"kind":"crop","params":{"width":100,"height":50}}"#)
        XCTAssertEqual(crop.text("unit"), "pixels")
        XCTAssertEqual(crop.text("anchor"), "topLeft")
        let text = try step(#"{"kind":"text","params":{"marginX":10,"marginY":10,"size":40}}"#)
        XCTAssertEqual([text.text("unit"), text.text("sizeUnit")], ["pixels", "points"])
        let share = try step(#"{"kind":"text","params":{"marginX":10,"size":5,"sizeUnit":"percentHeight"}}"#)
        XCTAssertEqual(share.number("sizePercent"), 5)
        XCTAssertEqual(share.text("sizeUnit"), "percentHeight")
        // A background written before it had a shape is the box it was.
        XCTAssertEqual(try step(#"{"kind":"text","params":{"background":true}}"#).text("backgroundShape"), "block")
        XCTAssertEqual(try step(#"{"kind":"text","params":{"background":false}}"#).text("backgroundShape"), "strips")
        XCTAssertEqual(ActionStep(.text).text("backgroundShape"), "strips")
        // A new action follows the size of the picture.
        for kind in [ActionKind.addBorder, .roundCorners, .watermark, .canvasResize, .crop, .text] {
            XCTAssertEqual(ActionStep(kind).text("unit"), "percent", "\(kind)")
        }
        XCTAssertEqual(ActionStep(.text).text("sizeUnit"), "percentLongest")
        // What is written is read back the same, whatever the unit.
        for step in [crop, text, share, ActionStep(.text), ActionStep(.crop)] {
            let written = try JSONDecoder().decode(ActionStep.self, from: JSONEncoder().encode(step))
            for key in step.params.keys where step.params[key]?.color == nil { XCTAssertEqual(written.params[key], step.params[key], key) }
        }
    }

    func testAnEditorShowsTheMeasuresOfTheUnitInUse() throws {
        func shown(_ step: ActionStep) -> [String] { step.kind.paramSpecs.filter { $0.isShown(in: step) }.map(\.key) }
        XCTAssertEqual(shown(ActionStep(.addBorder)), ["thickness", "softEdge", "color", "enlargeCanvas"])
        XCTAssertEqual(shown(try step(#"{"kind":"addBorder","params":{"width":12}}"#)), ["unit", "width", "softEdge", "color", "enlargeCanvas"])
        XCTAssertEqual(shown(ActionStep(.crop)), ["method", "unit", "anchor", "widthPercent", "heightPercent", "xPercent", "yPercent"])
        XCTAssertEqual(shown(ActionStep(.watermark)), ["path", "opacity", "sizing", "percent", "reference", "anchor", "distance", "shiftX", "shiftY"])
        XCTAssertEqual(shown(ActionStep(.watermark, params: ["sizing": .text("tile")])), ["path", "opacity", "sizing"])
        XCTAssertFalse(shown(ActionStep(.text, params: ["shadow": .bool(false)])).contains("shadowSoftness"))
        XCTAssertTrue(shown(ActionStep(.text)).contains("shadowSoftness"))
        XCTAssertFalse(shown(ActionStep(.text)).contains("backgroundShape"))
        XCTAssertTrue(shown(ActionStep(.text, params: ["background": .bool(true)])).contains("backgroundShape"))
    }

    func testCropAndCornersFollowTheSize() async {
        let crop = ActionStep(.crop, params: ["widthPercent": .number(50), "heightPercent": .number(25)])
        guard let c = await apply(crop) else { return }
        XCTAssertEqual([c.after.width, c.after.height], [80, 30])
        XCTAssertEqual(c.after.at(0, 0), c.before.at(40, 45))
        let edges = ActionStep(.crop, params: ["method": .text("edges"), "leftPercent": .number(10), "topPercent": .number(10)])
        guard let e = await apply(edges) else { return }
        XCTAssertEqual([e.after.width, e.after.height], [144, 108])
        XCTAssertEqual(e.after.at(0, 0), e.before.at(16, 12))
        // Half of the shortest side is a circle.
        guard let r = await apply(ActionStep(.roundCorners, params: ["radiusPercent": .number(50)])) else { return }
        XCTAssertEqual(r.after.at(5, 5)[3], 0)
        XCTAssertEqual(r.after.at(80, 1)[3], 255)
    }

    // MARK: Watermark and text

    func testTheWatermarkKeepsOneDistanceFromTheEdges() async {
        let dir = Fixture.tempDir()
        let mark = flat([1, 0, 0], width: 40, height: 20, in: dir, name: "mark")
        func place(_ anchor: String, _ more: [String: ParamValue] = [:]) async -> [Int] {
            let params: [String: ParamValue] = ["path": .text(mark.path), "opacity": .number(100), "sizing": .text("original"),
                                                "anchor": .text(anchor), "distance": .number(5)]
            guard let r = await apply(ActionStep(.watermark, params: params.merging(more) { $1 }),
                                      source: { self.flat([0, 0, 1], width: 400, height: 200, in: $0) }),
                  let b = box(r.after, where: { $0[0] > 128 }) else { return [] }
            return [b.left, b.top, 399 - b.right, 199 - b.bottom]
        }
        // 5% of 400 on both axes.
        let corner = await place("bottomRight")
        XCTAssertEqual(Array(corner.suffix(2)), [20, 20])
        let start = await place("topLeft")
        XCTAssertEqual(Array(start.prefix(2)), [20, 20])
        let top = await place("top")
        XCTAssertEqual(top, [180, 20, 180, 160])
        // The adjustments move it from there.
        let moved = await place("topLeft", ["shiftX": .number(10), "shiftY": .number(-2.5)])
        XCTAssertEqual(Array(moved.prefix(2)), [60, 10])
    }

    func testATextOnAFrameIsInTheMiddleOfItsBand() async {
        let border = ActionStep(.addBorder, params: ["thickness": .number(10), "color": .color(.white)])
        func band(_ anchor: String, _ steps: [ActionStep] = [], text: String = "HHH") async -> (top: Int, bottom: Int, height: Int)? {
            let caption = ActionStep(.text, params: ["text": .text(text), "anchor": .text(anchor), "color": .color(RGBAColor(red: 1, green: 0, blue: 0)),
                                                     "shadow": .bool(false), "sizePercent": .number(4)])
            let dir = Fixture.tempDir()
            let input = flat([0, 0, 1], width: 600, height: 400, in: dir)
            let s = await convert([input], recipe([border] + steps + [caption], folder: dir.appendingPathComponent("out")))
            guard let out = s.results.first?.outputs.first else { XCTFail("\(String(describing: s.results.first?.status))"); return nil }
            let p = Fixture.pixels(out)
            guard let b = box(p, where: { $0[0] > 200 && $0[1] < 90 && $0[2] < 90 }) else { XCTFail("no text"); return nil }
            return (b.top, b.bottom, p.height)
        }
        // The band is 60 pixels: the letters leave the same space above and below.
        if let b = await band("bottom") {
            XCTAssertEqual(Double(b.top - (b.height - 60)), Double(b.height - 1 - b.bottom), accuracy: 2, "\(b)")
        }
        if let t = await band("topLeft") { XCTAssertEqual(Double(t.top), Double(59 - t.bottom), accuracy: 2, "\(t)") }
        // The band follows a resize.
        let half = ActionStep(.resize, params: ["mode": .text("width"), "width": .number(360)])
        if let r = await band("bottomRight", [half]) {
            XCTAssertEqual(Double(r.top - (r.height - 30)), Double(r.height - 1 - r.bottom), accuracy: 2, "\(r)")
        }
        // After a crop there is no frame any more: the text keeps its distance from the edge.
        let crop = ActionStep(.crop, params: ["widthPercent": .number(100), "heightPercent": .number(50)])
        if let c = await band("bottom", [crop]) {
            XCTAssertEqual(Double(c.height - 1 - c.bottom), 14, accuracy: 2, "\(c)")
        }
    }

    func testATextKeepsOneDistanceFromTheEdgesAndItsLettersInThePicture() async {
        func gaps(_ anchor: String, distance: Double, text: String) async -> [Int] {
            let step = ActionStep(.text, params: ["text": .text(text), "anchor": .text(anchor), "distance": .number(distance), "sizePercent": .number(6),
                                                  "color": .color(RGBAColor(red: 1, green: 0, blue: 0)), "shadow": .bool(false)])
            guard let r = await apply(step, source: { self.flat([0, 0, 1], width: 600, height: 400, in: $0) }),
                  let b = box(r.after, where: { $0[0] > 128 }) else { return [] }
            return [b.left, b.top, 599 - b.right, 399 - b.bottom]
        }
        let start = await gaps("topLeft", distance: 5, text: "H")
        let end = await gaps("bottomRight", distance: 5, text: "H")
        guard start.count == 4, end.count == 4 else { return XCTFail("no text") }
        for gap in [start[0], start[1], end[2], end[3]] { XCTAssertEqual(Double(gap), 30, accuracy: 4, "\(start) \(end)") }
        // With no distance the tail of a letter is not cut.
        let tail = await gaps("bottom", distance: 0, text: "g")
        XCTAssertTrue(tail.count == 4 && tail[3] >= 0 && tail[3] <= 6, "\(tail)")
        let twice = await gaps("bottom", distance: 5, text: "g")
        XCTAssertTrue(twice.count == 4 && twice[3] < 30, "the tail goes below the baseline: \(twice)")
    }

    /// Behind each line a strip as long as the line, all in one shape; the box is as wide as the longest.
    func testTheGroundOfATextFollowsItsLines() async {
        func ground(_ shape: String, _ text: String, anchor: String = "left") async -> Fixture.Pixels? {
            let step = ActionStep(.text, params: ["text": .text(text), "anchor": .text(anchor), "distance": .number(5), "sizePercent": .number(8), "shadow": .bool(false),
                                                  "color": .color(.white), "background": .bool(true), "backgroundShape": .text(shape),
                                                  "backgroundColor": .color(RGBAColor(red: 1, green: 0, blue: 0))])
            return await apply(step, source: { self.flat([0, 0, 1], width: 600, height: 400, in: $0) })?.after
        }
        /// The widths of the red part, row by row, without those that have none.
        func widths(_ p: Fixture.Pixels) -> [Int] {
            (0..<p.height).compactMap { y in
                let red = (0..<p.width).filter { p.at($0, y)[0] > 128 }
                guard let first = red.first, let last = red.last else { return nil }
                return last - first + 1
            }
        }
        guard let strips = await ground("strips", "HHHHHHHH\nHH\nHHHHH"), let block = await ground("block", "HHHHHHHH\nHH\nHHHHH") else { return XCTFail("no text") }
        let s = widths(strips), b = widths(block)
        guard s.count > 60, b.count > 60 else { return XCTFail("no ground") }
        XCTAssertEqual(b.max(), b[b.count / 2], "the box has one width")
        // The middle line is the short one, and no row between the lines is empty.
        XCTAssertLessThan(s[s.count / 2], s[s.count / 6] / 2, "\(s)")
        XCTAssertGreaterThan(s[s.count * 5 / 6], s[s.count / 2])
        XCTAssertLessThan(s[s.count * 5 / 6], s[s.count / 6])
        // The corners are round: the first row is shorter than the line.
        XCTAssertLessThan(s[0], s[s.count / 6] - 6)
        XCTAssertEqual(b[0], b.max())
        // A line without words has no strip.
        guard let parted = await ground("strips", "HHHH\n\nHHHH") else { return XCTFail("no text") }
        let rows = (0..<parted.height).filter { y in (0..<parted.width).contains { parted.at($0, y)[0] > 128 } }
        XCTAssertGreaterThan(zip(rows, rows.dropFirst()).map { $1 - $0 }.max() ?? 0, 15)
    }

    /// On a frame a text is in the middle of the band. One taller than the band goes over the picture,
    /// and no line of it is cut by the edge of the image.
    func testATextTallerThanTheFrameStaysInside() async throws {
        let dir = Fixture.tempDir()
        let input = flat([0, 0, 1], width: 600, height: 400, in: dir)
        for anchor in ["bottom", "top"] {
            let text = ActionStep(.text, params: ["text": .text("HHH\nHHH\nHHH"), "anchor": .text(anchor), "sizePercent": .number(5), "shadow": .bool(false),
                                                  "color": .color(.white), "background": .bool(true), "backgroundShape": .text("block"),
                                                  "backgroundColor": .color(RGBAColor(red: 1, green: 0, blue: 0))])
            let r = recipe([ActionStep(.addBorder, params: ["thickness": .number(4), "color": .color(.black)]), text], folder: dir.appendingPathComponent(anchor))
            let s = await convert([input], r)
            let p = Fixture.pixels(try XCTUnwrap(s.results.first?.outputs.first))
            let red = (0..<p.height).filter { p.at(p.width / 2 - 38, $0)[0] > 128 || p.at(p.width / 2 - 42, $0)[0] > 128 }
            let first = try XCTUnwrap(red.first), last = try XCTUnwrap(red.last)
            // Three lines of 5% of the longest side, with their margins.
            XCTAssertGreaterThan(last - first, 100, "\(anchor): a line is cut")
            XCTAssertEqual(anchor == "top" ? first : p.height - 1 - last, 0, accuracy: 1, anchor)
        }
    }

    func testTheEstimateFollowsTheNewMeasures() {
        func size(_ step: ActionStep) -> CGSize { MemoryEstimate.sizes(source: CGSize(width: 400, height: 200), dpi: 72, steps: [step]).final }
        XCTAssertEqual(size(ActionStep(.addBorder, params: ["thickness": .number(4)])), CGSize(width: 432, height: 232))
        XCTAssertEqual(size(ActionStep(.crop, params: ["widthPercent": .number(50), "heightPercent": .number(50)])), CGSize(width: 200, height: 100))
        XCTAssertEqual(size(ActionStep(.canvasResize)), CGSize(width: 440, height: 220))
    }

    // MARK: Actions an editor offers

    func testTheActionsOfferedAreInTheirOrder() {
        // The alphabetical one, whatever the language of the names. The metadata have their own.
        for group in ActionGroup.allCases where group != .metadata {
            for name in [{ $0.rawValue }, { String($0.rawValue.reversed()) }] as [(ActionKind) -> String] {
                let list = group.actions(name: name).map(name)
                XCTAssertFalse(list.isEmpty)
                XCTAssertEqual(list, list.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
            }
        }
        XCTAssertEqual(ActionGroup.metadata.actions { $0.rawValue }, [.editIPTC, .setResolution, .shiftDate, .assignProfile, .convertProfile])
        let offered = ActionGroup.allCases.flatMap { $0.actions { $0.rawValue } }
        XCTAssertEqual(offered.count, 29)
        XCTAssertEqual(Set(offered), Set(ActionKind.allCases.filter(\.isOffered)))
        for group in ActionGroup.allCases { XCTAssertTrue(group.actions { $0.rawValue }.allSatisfy { $0.group == group }) }
        // The resize and the watermark are settings of the conversion; the text is an action like the others.
        XCTAssertFalse(offered.contains(.resize) || offered.contains(.watermark) || offered.contains(.qrCode) || offered.contains(.sepia))
        XCTAssertTrue(offered.contains(.text))
        // An action left out still has its group, for the recipes that hold it.
        XCTAssertEqual(ActionKind.watermark.group, .filters)
        XCTAssertEqual(ActionKind.curves.group, .adjustments)
    }

    func testARecipeWithAnActionNoLongerOfferedStillWorks() async {
        guard let r = await apply(ActionStep(.sepia)) else { return }
        XCTAssertTrue(r.after.differs(from: r.before))
    }

    func testATextAndAWatermarkAreAddedLast() {
        var r = Recipe()
        for kind in [ActionKind.text, .addBorder, .watermark, .curves] { r.add(ActionStep(kind)) }
        XCTAssertEqual(r.actions.map(\.kind), [.addBorder, .curves, .text, .watermark])
        // Moved by the person, they stay where they are.
        r.actions.swapAt(1, 2)
        XCTAssertEqual(r.add(ActionStep(.median)), 3)
        XCTAssertEqual(r.actions.map(\.kind), [.addBorder, .text, .curves, .median, .watermark])
    }

    // MARK: Color profile of the settings

    func testTheProfilesOfTheSettings() async throws {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir)
        let icc = dir.appendingPathComponent("custom.icc")
        try XCTUnwrap(CGColorSpace(name: CGColorSpace.itur_2020)?.copyICCData() as Data?).write(to: icc)
        func run(_ policy: ColorProfilePolicy, path: String = "", intent: RenderingIntent = .perceptual) async -> FileResult? {
            var r = recipe(format: .jpeg, folder: dir.appendingPathComponent(policy.rawValue + intent.rawValue))
            r.output.colorProfile = policy; r.output.colorProfilePath = path; r.output.renderingIntent = intent
            return await convert([input], r).results.first
        }
        func name(_ result: FileResult?) -> String { result?.outputs.first.flatMap { Fixture.properties($0)["ProfileName"] as? String } ?? "" }
        let p3 = await run(.displayP3)
        XCTAssertTrue(name(p3).contains("P3"), name(p3))
        // The colors are the same, written in another space.
        if let out = p3?.outputs.first {
            XCTAssertEqual(Fixture.pixels(out).at(80, 30)[0], Fixture.pixels(input).at(80, 30)[0], accuracy: 6)
        }
        let adobe = await run(.adobeRGB)
        XCTAssertTrue(name(adobe).contains("Adobe RGB"), name(adobe))
        let gray = await run(.gray)
        XCTAssertEqual(gray?.outputs.first.map { Fixture.properties($0)["ColorModel"] as? String }, "Gray")
        for intent in RenderingIntent.allCases {
            let file = await run(.file, path: icc.path, intent: intent)
            XCTAssertTrue(name(file).contains("2020"), "\(intent): \(name(file))")
        }
        // A file that is not a profile is an error that names it.
        let wrong = await run(.file, path: input.path)
        guard case .failed(let reason)? = wrong?.status else { return XCTFail("\(String(describing: wrong?.status))") }
        XCTAssertTrue(reason.contains(input.path), reason)
        // An action that asks for a profile comes first.
        var r = recipe([ActionStep(.convertProfile, params: ["profile": .text("displayP3")])], format: .jpeg, folder: dir.appendingPathComponent("a"))
        r.output.colorProfile = .adobeRGB
        let s = await convert([input], r)
        XCTAssertTrue(name(s.results.first).contains("P3"), name(s.results.first))
    }

    // MARK: Author and names of the profiles

    func testAProfileKeepsItsAuthor() throws {
        let store = ProfileStore(directory: Fixture.tempDir())
        var r = Recipe(actions: [ActionStep(.curves)])
        r.author = "Ada"
        let mine = try store.add(r, named: "Web")
        XCTAssertEqual(mine.recipe.author, "Ada")
        // The author is not a parameter: another one, or none, is the same profile.
        XCTAssertTrue(mine.recipe.isSameProfile(as: Recipe(actions: [ActionStep(.curves)])))
        let file = Fixture.tempDir().appendingPathComponent("web.ncp")
        try store.export(mine, to: file)
        let other = ProfileStore(directory: Fixture.tempDir())
        XCTAssertEqual(other.importFiles([file]).added.first?.recipe.author, "Ada")
        // A file that names no author stays without one.
        r.author = nil
        try r.profileData(named: "Old").write(to: file)
        XCTAssertEqual(other.importFiles([file]).added.first?.recipe.author, "")
        XCTAssertNil(try store.add(r, named: "Mine").recipe.author)
    }

    func testTheNameOfAProfileHasALongestLength() throws {
        let store = ProfileStore(directory: Fixture.tempDir())
        let long = String(repeating: "abcdefghi ", count: 8)
        let first = try store.add(Recipe(), named: long)
        XCTAssertLessThanOrEqual(first.name.count, ProfileStore.maxNameLength)
        // The number that makes a name free is inside the length too.
        let second = try store.add(Recipe(), named: store.freeName(long))
        XCTAssertLessThanOrEqual(second.name.count, ProfileStore.maxNameLength)
        XCTAssertTrue(second.name.hasSuffix(" 2"))
        XCTAssertNotEqual(first.name, second.name)
    }

    // MARK: Whole preview

    func testAPreviewWithoutALimitHasEveryPixel() throws {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 3_000, height: 2_000)
        let converter = NamiConverter()
        let whole = try converter.resultPreview(of: input, recipe: recipe(folder: dir), maxSide: nil)
        XCTAssertEqual([whole.image.width, whole.image.height], [3_000, 2_000])
        XCTAssertFalse(Fixture.pixels(whole.image).differs(from: Fixture.pixels(input)))
        XCTAssertEqual(try converter.originalPreview(of: input, maxSide: nil).image.width, 3_000)
        // Never larger than the picture.
        XCTAssertEqual(try converter.resultPreview(of: input, recipe: recipe(folder: dir), maxSide: 9_000).image.width, 3_000)
    }

    /// The factory white of a text can't be read on a white frame, whichever of the two is added first.
    func testATextStandsOutOnTheFrame() {
        for order in [[ActionKind.addBorder, .text], [.text, .addBorder]] {
            var r = Recipe()
            for kind in order { r.add(ActionStep(kind)) }
            XCTAssertEqual(r.actions.last?.color("color"), .black)
            XCTAssertEqual(r.actions.last?.bool("shadow"), false)
        }
        var dark = Recipe()
        dark.add(ActionStep(.addBorder, params: ["color": .color(.black)]))
        dark.add(ActionStep(.text))
        XCTAssertEqual(dark.actions.last?.color("color"), .white)
        var chosen = Recipe()
        chosen.add(ActionStep(.addBorder))
        let red = RGBAColor(red: 1, green: 0, blue: 0)
        chosen.add(ActionStep(.text, params: ["color": .color(red)]))
        XCTAssertEqual(chosen.actions.last?.color("color"), red)
        var alone = Recipe()
        alone.add(ActionStep(.text))
        XCTAssertEqual(alone.actions.last?.color("color"), .white)
    }
}
