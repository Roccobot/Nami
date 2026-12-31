import XCTest
import CoreGraphics
@testable import NamiConvertCore

/// The order of the work, and the recipes written by the older versions.
final class RecipeTests: XCTestCase {
    private func json(_ text: String) throws -> Recipe { try Recipe(jsonData: Data(text.utf8)) }

    // MARK: Order of the work

    func testTheStepsFollowTheSettings() {
        var r = Recipe(actions: [ActionStep(.invert), ActionStep(.mirror)])
        XCTAssertEqual([r.resize.isEnabled, r.resizeFirst, r.watermark.isEnabled], [false, false, false])
        XCTAssertEqual(r.steps.map(\.kind), [.invert, .mirror])
        r.resize.isEnabled = true
        XCTAssertEqual(r.steps.map(\.kind), [.invert, .mirror, .resize])
        r.watermark.isEnabled = true
        XCTAssertEqual(r.steps.map(\.kind), [.invert, .mirror, .resize, .watermark])
        // The resize can come first; the watermark is always the last.
        r.resizeFirst = true
        XCTAssertEqual(r.steps.map(\.kind), [.resize, .invert, .mirror, .watermark])
        r.actionsEnabled = false
        XCTAssertEqual(r.steps.map(\.kind), [.resize, .watermark])
        r.resize.isEnabled = false
        XCTAssertEqual(r.steps.map(\.kind), [.watermark])
        r.watermark.isEnabled = false
        XCTAssertEqual(r.steps.count, 0)
        // What is off stays in the recipe.
        XCTAssertEqual(r.actions.count, 2)
        // Only a resize can be the resize of the conversion, and only a watermark its watermark.
        let odd = Recipe(resize: ActionStep(.invert), watermark: ActionStep(.text))
        XCTAssertEqual([odd.resize.kind, odd.watermark.kind], [.resize, .watermark])
        XCTAssertEqual(odd.steps.count, 0)
    }

    /// The files, the picture of the window, the names and the estimate of the memory follow the same steps.
    func testEverythingFollowsTheOrderOfTheSteps() async throws {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 400, height: 200)
        let mark = Fixture.png(in: dir, name: "mark", width: 40, height: 20)
        let stamp = Fixture.pixels(mark)
        let converter = NamiConverter()
        // A border of 10 pixels: added after the resize it stays 10, added before it is made smaller.
        for (isFirst, wanted, peak) in [(false, CGSize(width: 200, height: 105), 420.0 * 220), (true, CGSize(width: 220, height: 120), 400.0 * 200)] {
            var r = recipe([ActionStep(.addBorder, params: ["width": .number(10)])], folder: dir.appendingPathComponent("out\(isFirst)"))
            r.resize = ActionStep(.resize, params: ["mode": .text("width"), "width": .number(200)])
            r.resizeFirst = isFirst
            r.watermark = ActionStep(.watermark, params: ["path": .text(mark.path), "opacity": .number(100), "sizing": .text("original"),
                                                          "anchor": .text("bottomRight"), "offsetX": .number(0), "offsetY": .number(0)])
            r.output.filenamePattern = "{name}_{outwidth}x{outheight}"
            let s = await convert([input], r)
            let out = try XCTUnwrap(s.results.first?.outputs.first, "\(String(describing: s.results.first?.status))")
            XCTAssertEqual(out.lastPathComponent, "sample_\(Int(wanted.width))x\(Int(wanted.height)).png")
            let p = Fixture.pixels(out)
            XCTAssertEqual(CGSize(width: p.width, height: p.height), wanted)
            // The watermark has the size of its file in both cases: nothing works on it afterwards.
            for (x, y) in [(0, 0), (5, 4), (20, 10), (39, 19)] {
                XCTAssertEqual(p.at(p.width - 40 + x, p.height - 20 + y), stamp.at(x, y), "first \(isFirst): \(x), \(y)")
            }
            let shown = try converter.resultPreview(of: input, recipe: r, maxSide: nil)
            XCTAssertEqual(shown.pixelSize, wanted)
            XCTAssertEqual(Fixture.pixels(shown.image).data, p.data, "first \(isFirst): the picture is not the file")
            let estimate = MemoryEstimate.sizes(source: CGSize(width: 400, height: 200), dpi: 72, steps: r.steps)
            XCTAssertEqual(estimate.final, wanted)
            XCTAssertEqual(estimate.peak, peak)
        }
    }

    func testAWatermarkWithoutAFileFailsAndSaysSo() async {
        let dir = Fixture.tempDir()
        var r = recipe(folder: dir.appendingPathComponent("out"))
        r.watermark.isEnabled = true
        let inputs = [Fixture.png(in: dir, name: "a"), Fixture.png(in: dir, name: "b")]
        let s = await convert(inputs, r)
        XCTAssertEqual(s.results.map(\.status), Array(repeating: .failed(NamiConvertError.noFileChosen(.watermark).localizedDescription), count: 2))
        XCTAssertThrowsError(try NamiConverter().resultPreview(of: inputs[0], recipe: r, maxSide: 100)) {
            guard case .noFileChosen(.watermark)? = $0 as? NamiConvertError else { return XCTFail("\($0)") }
        }
    }

    // MARK: Older versions

    func testWhatIsWrittenIsReadBackTheSame() throws {
        var r = Recipe(name: "x", actions: [ActionStep(.invert), ActionStep(.watermark)], resize: ActionStep(.resize, params: ["width": .number(300)]),
                       resizeFirst: true, watermark: ActionStep(.watermark, params: ["path": .text("/a/b.png")]), actionsEnabled: false)
        r.output.format = .webp
        r.author = "Ada"
        XCTAssertEqual(try Recipe(jsonData: r.jsonData()), r)
        let text = String(decoding: try r.jsonData(), as: UTF8.self)
        XCTAssertFalse(text.contains("resizeAfterActions"))
        // A recipe of today, or one that states no version, is read as it is written.
        let mark = #"{"kind":"watermark","params":{"path":"/a/b.png"}}"#
        for version in [#""version":3,"#, ""] {
            let now = try json("{\(version)\"actions\":[{\"kind\":\"resize\"},\(mark)],\"resize\":{\"kind\":\"resize\"},\"resizeAfterActions\":false}")
            XCTAssertEqual(now.actions.map(\.kind), [.resize, .watermark], version)
            XCTAssertTrue(now.resize.isEnabled)
            XCTAssertFalse(now.resizeFirst, version)
            XCTAssertFalse(now.watermark.isEnabled, version)
        }
        XCTAssertThrowsError(try json(#"{"version":99}"#))
    }

    func testAResizeThatIsOnKeepsItsPlace() throws {
        func old(_ enabled: Bool, _ after: String) throws -> Recipe {
            try json(#"{"version":2,"actions":[{"kind":"invert"}],"resize":{"kind":"resize","enabled":\#(enabled),"params":{"width":640}}\#(after)}"#)
        }
        // On, it is applied where it was. Without the key it came before the actions.
        for (after, isFirst) in [(#","resizeAfterActions":false"#, true), (#","resizeAfterActions":true"#, false), ("", true)] {
            let r = try old(true, after)
            XCTAssertEqual(r.version, Recipe.currentVersion)
            XCTAssertEqual(r.resizeFirst, isFirst, after)
            XCTAssertEqual(r.steps.map(\.kind), isFirst ? [.resize, .invert] : [.invert, .resize], after)
            XCTAssertEqual(r.resize.number("width"), 640)
        }
        // Off, it takes the usual place, and keeps its values.
        for after in [#","resizeAfterActions":false"#, #","resizeAfterActions":true"#, ""] {
            let r = try old(false, after)
            XCTAssertFalse(r.resizeFirst, after)
            XCTAssertFalse(r.resize.isEnabled)
            XCTAssertEqual(r.resize.number("width"), 640)
        }
    }

    func testARecipeOfTheFirstVersionKeepsItsResize() throws {
        // One resize at the start of the chain becomes the resize of the conversion, before the actions.
        let first = try json(#"{"version":1,"actions":[{"kind":"resize","params":{"mode":"width","width":640}},{"kind":"invert"}]}"#)
        XCTAssertEqual(first.version, Recipe.currentVersion)
        XCTAssertEqual(first.actions.map(\.kind), [.invert])
        XCTAssertTrue(first.resize.isEnabled)
        XCTAssertEqual(first.resize.number("width"), 640)
        XCTAssertTrue(first.resizeFirst)
        XCTAssertEqual(first.steps.map(\.kind), [.resize, .invert])
        // At the end of the chain it comes after the actions.
        let last = try json(#"{"version":1,"actions":[{"kind":"invert"},{"kind":"resize"}]}"#)
        XCTAssertFalse(last.resizeFirst)
        XCTAssertEqual(last.steps.map(\.kind), [.invert, .resize])
        let off = try json(#"{"version":1,"actions":[{"kind":"resize","enabled":false},{"kind":"invert"}]}"#)
        XCTAssertEqual(off.actions.map(\.kind), [.invert])
        XCTAssertEqual([off.resize.isEnabled, off.resizeFirst], [false, false])
        // In the middle of the chain, or more than once, it stays where it is: the work does not change.
        let middle = try json(#"{"version":1,"actions":[{"kind":"invert"},{"kind":"resize"},{"kind":"mirror"}]}"#)
        XCTAssertEqual(middle.actions.map(\.kind), [.invert, .resize, .mirror])
        XCTAssertFalse(middle.resize.isEnabled)
        let twice = try json(#"{"version":1,"actions":[{"kind":"resize"},{"kind":"resize"}]}"#)
        XCTAssertEqual(twice.steps.map(\.kind), [.resize, .resize])
        // The second version could already have a resize in the chain: it stays there.
        XCTAssertEqual(try json(#"{"version":2,"actions":[{"kind":"resize"},{"kind":"invert"}]}"#).actions.map(\.kind), [.resize, .invert])
        // The watermark after the resize of a first version becomes the one of the conversion, and the resize stays in the chain.
        let both = try json(#"{"version":1,"actions":[{"kind":"invert"},{"kind":"resize"},{"kind":"watermark"}]}"#)
        XCTAssertEqual(both.steps.map(\.kind), [.invert, .resize, .watermark])
        XCTAssertTrue(both.watermark.isEnabled)
    }

    /// An action of a recipe of the second version.
    private func action(_ kind: ActionKind, _ params: String = "", isOn: Bool = true) -> String {
        #"{"kind":"\#(kind.rawValue)","enabled":\#(isOn),"params":{\#(params)}}"#
    }

    private func second(_ actions: [String], _ more: String = "") throws -> Recipe {
        try json(#"{"version":2,"actions":[\#(actions.joined(separator: ","))]\#(more)}"#)
    }

    func testTheLastWatermarkBecomesTheOneOfTheConversion() throws {
        let mark = action(.watermark, #""path":"/a/last.png","opacity":70"#)
        func check(_ actions: [String], leaves kinds: [ActionKind], _ why: String, line: UInt = #line) throws {
            let r = try second(actions)
            XCTAssertEqual(r.actions.map(\.kind), kinds, why, line: line)
            XCTAssertTrue(r.watermark.isEnabled, why, line: line)
            XCTAssertEqual(r.watermark.text("path"), "/a/last.png", why, line: line)
            XCTAssertEqual(r.watermark.number("opacity"), 70, why, line: line)
            XCTAssertEqual(r.steps.last?.kind, .watermark, why, line: line)
        }
        try check([mark], leaves: [], "alone")
        try check([action(.invert), mark], leaves: [.invert], "at the end")
        try check([mark, action(.text), action(.text)], leaves: [.text, .text], "before texts only")
        // What does not touch the picture does not count: an action that is off, and the ones on the metadata.
        try check([mark, action(.invert, isOn: false), action(.text)], leaves: [.invert, .text], "before an action that is off")
        try check([mark, action(.editIPTC), action(.shiftDate), action(.removeGPS), action(.setResolution)],
                  leaves: [.editIPTC, .shiftDate, .removeGPS, .setResolution], "before the metadata")
        // The other watermarks stay in the chain, and go on working.
        try check([action(.watermark, #""path":"/a/one.png""#), action(.invert), action(.watermark, #""path":"/a/two.png""#), mark],
                  leaves: [.watermark, .invert, .watermark], "after others")
    }

    func testAWatermarkWithSomethingAfterItStaysInTheChain() throws {
        let mark = action(.watermark, #""path":"/a/last.png""#)
        func check(_ r: Recipe, _ kinds: [ActionKind], _ why: String, line: UInt = #line) {
            XCTAssertEqual(r.actions.map(\.kind), kinds, why, line: line)
            XCTAssertEqual(r.watermark.params, ActionKind.watermark.defaultParams, why, line: line)
            XCTAssertFalse(r.watermark.isEnabled, why, line: line)
        }
        check(try second([mark, action(.addBorder)]), [.watermark, .addBorder], "a border after it")
        check(try second([mark, action(.text), action(.invert)]), [.watermark, .text, .invert], "a color after a text")
        check(try second([mark, mark, action(.rotate)]), [.watermark, .watermark, .rotate], "two, and an action after them")
        // This resolution makes the picture larger.
        check(try second([mark, action(.setResolution, #""dpi":300,"keepPrintSize":true"#)]), [.watermark, .setResolution], "the print size kept")
        check(try second([]), [], "none")
    }

    /// A resize after the chain made a watermark measured in pixels smaller: as the last step it would be larger.
    func testAWatermarkInPixelsStaysWhereTheResizeScalesIt() throws {
        let resize = #","resize":{"kind":"resize","enabled":true},"resizeAfterActions":true"#
        let before = #","resize":{"kind":"resize","enabled":true},"resizeAfterActions":false"#
        for params in [#""sizing":"original""#, #""sizing":"tile""#, #""offsetX":-20,"offsetY":-20"#] {
            let mark = action(.watermark, params)
            XCTAssertEqual(try second([mark], resize).steps.map(\.kind), [.watermark, .resize], params)
            XCTAssertFalse(try second([mark], resize).watermark.isEnabled, params)
            // With the resize before the chain, or off, nothing scales it.
            XCTAssertEqual(try second([mark], before).steps.map(\.kind), [.resize, .watermark], params)
            XCTAssertTrue(try second([mark], before).watermark.isEnabled, params)
            XCTAssertTrue(try second([mark]).watermark.isEnabled, params)
        }
        // Measured on the picture it looks the same in both places.
        for params in ["", #""sizing":"stretch""#] {
            let r = try second([action(.watermark, params)], resize)
            XCTAssertEqual(r.steps.map(\.kind), [.resize, .watermark], params)
            XCTAssertTrue(r.watermark.isEnabled, params)
        }
    }

    func testAWatermarkThatIsOffStaysOff() throws {
        let path = #""path":"/a/last.png""#
        let off = try second([action(.invert), action(.watermark, path, isOn: false)])
        XCTAssertEqual(off.steps.map(\.kind), [.invert])
        XCTAssertFalse(off.watermark.isEnabled)
        XCTAssertEqual(off.watermark.text("path"), "/a/last.png")
        // With the whole chain off, its watermark was not applied either.
        let chain = try second([action(.invert), action(.watermark, path)], #","actionsEnabled":false"#)
        XCTAssertEqual(chain.steps.count, 0)
        XCTAssertFalse(chain.watermark.isEnabled)
        XCTAssertEqual(chain.watermark.text("path"), "/a/last.png")
    }

    /// An older recipe gives the picture it gave.
    func testAnOlderRecipeGivesTheSamePicture() async throws {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 400, height: 200)
        let path = #""path":"\#(Fixture.png(in: dir, name: "mark", width: 40, height: 20, alpha: true).path)""#
        let mark = action(.watermark, path), pixels = action(.watermark, path + #","sizing":"original""#)
        let resize = #""resize":{"kind":"resize","enabled":true,"params":{"mode":"width","width":200}}"#
        // Each recipe, and its steps as the second version ran them.
        let cases: [(actions: [String], more: String, steps: [ActionKind])] = [
            ([action(.invert), mark], "", [.invert, .watermark]),
            ([action(.invert), mark, action(.addBorder, isOn: false), action(.shiftDate)], "", [.invert, .watermark, .shiftDate]),
            ([mark, action(.invert)], "", [.watermark, .invert]),
            ([mark, pixels, mark], "", [.watermark, .watermark, .watermark]),
            ([action(.addBorder), pixels], "," + resize + #","resizeAfterActions":false"#, [.resize, .addBorder, .watermark]),
            ([action(.addBorder), pixels], "," + resize + #","resizeAfterActions":true"#, [.addBorder, .watermark, .resize]),
            ([action(.invert), mark], "," + resize + #","resizeAfterActions":false,"actionsEnabled":false"#, [.resize]),
        ]
        let converter = NamiConverter()
        for (n, old) in cases.enumerated() {
            let r = try second(old.actions, old.more)
            var kept = try json(#"{"version":3,"actions":[\#(old.actions.joined(separator: ","))]\#(old.more)}"#)
            // The chain written out in the old order.
            var chain = kept.actions.filter(\.isEnabled)
            if !kept.actionsEnabled { chain = [] }
            if kept.resize.isEnabled { chain.insert(kept.resize, at: old.more.contains("resizeAfterActions\":true") ? chain.count : 0) }
            kept = Recipe(actions: chain, output: kept.output)
            XCTAssertEqual(kept.steps.map(\.kind), old.steps, "\(n)")
            let before = Fixture.pixels(try converter.resultPreview(of: input, recipe: kept, maxSide: nil).image)
            let after = Fixture.pixels(try converter.resultPreview(of: input, recipe: r, maxSide: nil).image)
            XCTAssertEqual([before.width, before.height], [after.width, after.height], "\(n)")
            XCTAssertEqual(before.data, after.data, "\(n): another picture")
        }
    }

    /// The profiles on disk are the recipes of older versions as well: they are read the same way.
    func testAnOlderProfileOnDiskIsRead() throws {
        let dir = Fixture.tempDir()
        let text = #"{"version":2,"name":"Old","actions":[{"kind":"rotate"},{"kind":"watermark","params":{"path":"~/logo.png"}}],"resize":{"kind":"resize","enabled":true},"output":{"format":"jpeg","allowOverwritingOriginals":true}}"#
        try Data(text.utf8).write(to: dir.appendingPathComponent("Old.ncp"))
        let store = ProfileStore(directory: dir)
        let profile = try XCTUnwrap(store.userProfiles.first)
        XCTAssertEqual(profile.recipe.steps.map(\.kind), [.resize, .rotate, .watermark])
        XCTAssertEqual(profile.recipe.watermark.text("path"), "~/logo.png")
        // A recipe of the window written by the same version is still this profile.
        XCTAssertTrue(profile.recipe.isSameProfile(as: try json(text)))
        // Signed, the file keeps its version and gives the same recipe.
        XCTAssertEqual(store.sign(as: "Ada"), 1)
        XCTAssertTrue(try XCTUnwrap(store.userProfiles.first).recipe.isSameProfile(as: profile.recipe))
        XCTAssertEqual(store.userProfiles.first?.recipe.author, "Ada")
        // Written again it is one of today.
        try store.rename("Old.ncp", to: "New")
        let written = try String(contentsOf: dir.appendingPathComponent("New.ncp"), encoding: .utf8)
        XCTAssertTrue(written.contains("\"version\" : \(Recipe.currentVersion)"))
        XCTAssertFalse(written.contains("allowOverwritingOriginals"))
    }
}
