import AppKit
import XCTest
@testable import NamiAnnotateCore
@testable import NamiAnnotateUI

final class WindowTests: XCTestCase {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    // MARK: Texts

    func testEveryTextIsThereInBothLanguages() throws {
        for language in ["en", "it"] {
            let path = try XCTUnwrap(T.bundle.path(forResource: language, ofType: "lproj")), bundle = try XCTUnwrap(Bundle(path: path))
            func has(_ key: String) -> Bool { bundle.localizedString(forKey: key, value: "?", table: nil) != "?" }
            for t in Tool.allCases { XCTAssertTrue(has("tool.\(t.rawValue)"), t.rawValue) }
            for k in Mark.Kind.allCases { XCTAssertTrue(has("kind.\(k.rawValue)"), k.rawValue) }
            for kind in Adjustments.kinds {
                XCTAssertTrue(has("module.\(kind.rawValue)"), kind.rawValue)
                for spec in kind.paramSpecs {
                    XCTAssertTrue(has("module.\(kind.rawValue).\(spec.key)"), "\(kind.rawValue).\(spec.key)")
                    if case .choice(let list) = spec.kind { for c in list { XCTAssertTrue(has("choice.\(c)"), c) } }
                }
            }
        }
    }

    func testEveryIconIsDrawn() {
        for t in Tool.allCases {
            let box = Glyph.parse(Icons.tool(t.rawValue)).boundingBoxOfPath
            XCTAssertFalse(box.isNull, t.rawValue)
            XCTAssertTrue(CGRect(x: 2, y: 2, width: 20.5, height: 20).contains(box), "\(t.rawValue) \(box)")
        }
    }

    // MARK: Drawing

    func testThePointerDrawsWithTheToolInUse() throws {
        let s = try Studio()
        s.key("r")
        XCTAssertEqual(s.editor.tool, .rectangle)
        s.drag(point(0.2, 0.2), point(0.5, 0.4), .command)
        let m = try XCTUnwrap(s.editor.chosen.first)
        XCTAssertEqual(m.kind, .rectangle)
        XCTAssertEqual(m.size.width, 0.3, accuracy: 0.002)
        XCTAssertEqual(m.center.y, 0.3, accuracy: 0.002)
        s.settle()
        XCTAssertTrue(s.window.isDocumentEdited)
        s.key("z", .command)
        XCTAssertTrue(s.editor.marks.isEmpty)
        s.settle()
        XCTAssertFalse(s.window.isDocumentEdited)
    }

    func testTheKeysOfTheWindow() throws {
        let s = try Studio()
        s.key("a")
        s.drag(point(0.2, 0.2), point(0.5, 0.4))
        XCTAssertTrue(s.key("d", .command))
        XCTAssertEqual(s.editor.marks.count, 2)
        XCTAssertTrue(s.key("a", .command))
        XCTAssertEqual(s.editor.selection.count, 2)
        let before = s.editor.marks[0].extent.minX
        XCTAssertTrue(s.key("", code: 124))
        XCTAssertEqual((s.editor.marks[0].extent.minX - before) * s.editor.scale, 1, accuracy: 1e-6)
        XCTAssertTrue(s.key("", .shift, code: 123))
        XCTAssertEqual((s.editor.marks[0].extent.minX - before) * s.editor.scale, -9, accuracy: 1e-6)
        XCTAssertTrue(s.key("\u{1b}", code: 53))
        XCTAssertTrue(s.editor.selection.isEmpty)
        XCTAssertTrue(s.key("\t", code: 48))
        XCTAssertTrue(s.controller.model.isWide)
        XCTAssertFalse(s.key("q", .command))
        XCTAssertFalse(s.key("h", .command))
        s.key("a", .command)
        XCTAssertTrue(s.key("\u{7f}", code: 51))
        XCTAssertTrue(s.editor.marks.isEmpty)
    }

    func testTheColumnFollowsTheToolAndTheMark() throws {
        let s = try Studio()
        func sliders(_ view: NSView?) -> [TrackSlider] { (view?.subviews ?? []).flatMap { [$0 as? TrackSlider].compactMap { $0 } + sliders($0) } }
        func count() -> Int { s.settle(); return sliders(s.window.contentView).count }
        func angle() -> Double? { sliders(s.window.contentView).first { $0.maxValue == 180 }?.doubleValue }
        // A line and a rectangle have the same values, and the rectangle has those of its fill too.
        s.key("a")
        XCTAssertEqual(count(), 3)
        s.key("r")
        XCTAssertEqual(count(), 5)
        s.key("l")
        XCTAssertEqual(count(), 3)
        // Two rectangles with the same look and another angle.
        s.key("r")
        s.drag(point(0.1, 0.1), point(0.3, 0.2), .command)
        s.drag(point(0.5, 0.1), point(0.7, 0.2), .command)
        s.editor.step { s.editor.setAngle(30) }
        XCTAssertEqual(count(), 6)
        XCTAssertEqual(angle(), 30)
        s.editor.choose([s.editor.marks[0].id])
        XCTAssertEqual(count(), 6)
        XCTAssertEqual(angle(), 0)
    }

    func testWordsAreTypedInTheirPlace() throws {
        let s = try Studio()
        s.key("t")
        s.click(point(0.5, 0.3))
        s.settle()
        let text = try XCTUnwrap(s.window.firstResponder as? NSTextView)
        // While typing, the letters are not keys of the tools.
        text.insertText("Vela", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(s.editor.marks.first?.words, "Vela")
        text.insertText("\nrossa", replacementRange: NSRange(location: NSNotFound, length: 0))
        s.settle()
        text.cancelOperation(nil)
        s.settle()
        XCTAssertNil(s.editor.typing)
        XCTAssertEqual(s.editor.marks.first?.words, "Vela\nrossa")
        XCTAssertTrue(s.window.firstResponder === s.stage)
        s.editor.undo()
        XCTAssertTrue(s.editor.marks.isEmpty)
    }

    /// The letters of the field are where the picture will have them.
    func testTheFieldHasTheLettersOfThePicture() throws {
        let s = try Studio()
        for (words, side) in [("Vento di nord-ovest\nforza 4", Look.Alignment.center), ("Una riga che va a capo da sola", .left)] {
            s.editor.pick(.text)
            s.click(point(0.5, 0.3))
            s.settle()
            let text = try XCTUnwrap(s.window.firstResponder as? NSTextView)
            s.editor.setLook { $0.alignment = side; $0.face = "Grandstander" }
            text.insertText(words, replacementRange: NSRange(location: NSNotFound, length: 0))
            s.settle()
            let m = try XCTUnwrap(s.editor.chosen.first), lines = try XCTUnwrap(m.lettering?.lines), manager = try XCTUnwrap(text.layoutManager)
            var found = 0
            manager.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: manager.numberOfGlyphs)) { _, used, _, _, _ in
                XCTAssertEqual(used.width / Lettering.board, lines[found].width, accuracy: 0.002)
                found += 1
            }
            XCTAssertEqual(found, lines.count)
            s.editor.endTyping()
            s.editor.remove()
        }
    }

    // MARK: Values

    func testASliderIsOneStepAndADoubleClickIsAnother() throws {
        let s = try Studio()
        s.key("r")
        s.drag(point(0.2, 0.2), point(0.5, 0.4))
        let slider = TrackSlider(value: 0.95, minValue: 0.1, maxValue: 1, target: nil, action: nil)
        slider.editor = s.editor
        slider.onChange = { v in s.editor.setLook { $0.alpha = v } }
        slider.onHome = { s.editor.setLook { $0.alpha = Look.standard(.shape).alpha } }
        slider.doubleValue = 0.4
        slider.changed()
        XCTAssertEqual(s.editor.chosen[0].look.alpha, 0.4)
        slider.goHome()
        XCTAssertEqual(s.editor.chosen[0].look.alpha, 0.95)
        s.editor.undo()
        XCTAssertEqual(s.editor.chosen[0].look.alpha, 0.4)
        s.editor.undo()
        XCTAssertEqual(s.editor.chosen[0].look.alpha, 0.95)
    }

    /// With the events of a real pointer: macOS moves the knob under it again when the button comes up.
    func testADoubleClickOnASliderGoesHome() throws {
        let s = try Studio()
        s.key("r")
        s.drag(point(0.2, 0.2), point(0.5, 0.4))
        s.showUnseen()
        let slider = try XCTUnwrap(s.every(TrackSlider.self).first { $0.accessibilityLabel() == T.t("param.angle") })
        let place = slider.convert(NSPoint(x: slider.bounds.width * 0.3, y: slider.bounds.midY), to: nil)
        s.press(at: place, clicks: 1)
        XCTAssertLessThan(s.editor.chosen[0].angle, -10)
        s.press(at: place, clicks: 2)
        XCTAssertEqual(s.editor.chosen[0].angle, 0)
        XCTAssertEqual(slider.doubleValue, 0)
        // With the click before it, nothing has changed: the step to undo is the rectangle
        s.editor.undo()
        XCTAssertTrue(s.editor.marks.isEmpty)
    }

    /// The window of the system for the colors goes with the palette it was opened from.
    func testTheColorWindowGoesWithItsPalette() throws {
        let s = try Studio()
        s.key("r")
        s.drag(point(0.2, 0.2), point(0.5, 0.4))
        s.showUnseen()
        let window = ColorWindow.shared, palette = UUID()
        var ink: Ink?
        window.open(Ink(0x123456), for: palette, editor: s.editor, isSeen: false) { ink = $0 }
        NSColorPanel.shared.color = NSColor(srgbRed: 1, green: 0.5, blue: 0, alpha: 1)
        s.settle()
        XCTAssertEqual(ink, Ink(0xFF8000))
        ink = nil
        window.follow(Ink(0x00FF00), for: palette)
        XCTAssertNil(ink)
        window.leave(palette: UUID())
        NSColorPanel.shared.color = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
        s.settle()
        XCTAssertEqual(ink, Ink(0x0000FF))
        ink = nil
        window.leave(palette: palette)
        NSColorPanel.shared.color = NSColor(srgbRed: 1, green: 0, blue: 1, alpha: 1)
        s.settle()
        XCTAssertNil(ink)
    }

    func testTheLightnessRestsOnTheColor() {
        XCTAssertEqual(LightGlide.light(at: -50, width: 224), -1)
        XCTAssertEqual(LightGlide.light(at: 500, width: 224), 1)
        let middle = (11 + 224.0 - 5 - 34 - 10) / 2
        XCTAssertEqual(LightGlide.light(at: middle + 3, width: 224), 0)
        XCTAssertGreaterThan(LightGlide.light(at: middle + 8, width: 224), 0)
    }

    // MARK: Images on top, clipboard

    func testAnImageIsPlacedOnTop() throws {
        let s = try Studio(), file = s.folder.appendingPathComponent("Logo.png")
        try Editor.png(Studio.picture(600, 600))!.write(to: file)
        var failed: [String]?
        s.session.lay([file, s.folder.appendingPathComponent("Manca.png")]) { failed = $0 }
        s.wait { failed != nil }
        XCTAssertEqual(failed, ["Manca.png"])
        let m = try XCTUnwrap(s.editor.chosen.first)
        XCTAssertEqual(m.kind, .image)
        XCTAssertEqual(m.title, "Logo.png")
        XCTAssertEqual(m.size.width, 0.2, accuracy: 1e-6)
    }

    func testMarksAndImagesArePasted() throws {
        let s = try Studio(), board = NSPasteboard(name: NSPasteboard.Name("NamiAnnotateUITests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        s.key("r")
        s.drag(point(0.2, 0.2), point(0.5, 0.4))
        board.clearContents()
        board.setData(s.editor.clip()!, forType: NSPasteboard.PasteboardType(Editor.clipType))
        s.controller.paste(from: board)
        XCTAssertEqual(s.editor.marks.count, 2)
        board.clearContents()
        board.setData(Editor.png(Studio.picture(300, 200))!, forType: .png)
        s.controller.paste(from: board)
        XCTAssertEqual(s.editor.marks.last?.kind, .image)
    }

    // MARK: Copies

    func testACopyIsUpdatedAndTheOriginalStays() throws {
        let s = try Studio(), original = try Data(contentsOf: s.photo), copy = s.folder.appendingPathComponent(s.session.usualName + ".png")
        XCTAssertTrue(s.controller.windowShouldClose(s.window))
        s.key("r")
        s.drag(point(0.2, 0.2), point(0.5, 0.4))
        XCTAssertTrue(s.controller.hasUnsavedWork)
        var answer: Error??
        s.session.save(to: copy, format: .png) { answer = .some($0) }
        s.wait { answer != nil }
        XCTAssertNil(answer!)
        XCTAssertFalse(s.controller.hasUnsavedWork)
        XCTAssertTrue(s.controller.windowShouldClose(s.window))
        let first = try Data(contentsOf: copy)
        s.editor.setLook { $0.ink = .black }
        s.editor.step { s.editor.setLook { $0.width = 0.03 } }
        XCTAssertTrue(s.controller.hasUnsavedWork)
        var isDone = false
        s.controller.save { isDone = $0 }
        s.wait { isDone }
        XCTAssertNotEqual(try Data(contentsOf: copy), first)
        XCTAssertEqual(try Data(contentsOf: s.photo), original)
        // The original can't be chosen, not even through a link.
        let link = s.folder.appendingPathComponent("Collegamento.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: s.photo)
        let choice = SaveChoice(session: s.session)
        for url in [s.photo, link] {
            XCTAssertThrowsError(try choice.panel(self, validate: url)) { XCTAssertEqual($0.localizedDescription, T.t("save.original")) }
        }
        XCTAssertNoThrow(try choice.panel(self, validate: copy))
    }

    func testTheModulesShowThePictureAndCanBeUndone() throws {
        let s = try Studio(pixels: (1_200, 800)), before = s.session.photo
        var step = s.editor.drawing.adjustments[.exposure]
        step.isEnabled = true
        step.params["stops"] = .number(1)
        s.editor.step { s.editor.setAdjustment(step) }
        XCTAssertTrue(s.session.isDirty)
        s.wait { !s.session.isAdjusting }
        XCTAssertFalse(s.session.photo === before)
        s.editor.undo()
        s.wait { !s.session.isAdjusting }
        XCTAssertTrue(s.session.photo === before)
        XCTAssertFalse(s.session.isDirty)
    }

    func testAFileThatIsNoPictureIsTold() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).jpg")
        try Data("no".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let session = AnnotateSession(url: url, converter: .init(), general: { .init() }, defaults: UserDefaults(suiteName: "NamiAnnotateUITests.none")!)
        let isOpen = expectation(description: "open")
        session.open { isOpen.fulfill() }
        wait(for: [isOpen], timeout: 60)
        guard case .failed(let reason) = session.state else { return XCTFail("it opened") }
        XCTAssertFalse(reason.isEmpty)
    }

    // MARK: Looks

    /// Pictures of the window, to look at.
    func testTheWindowIsDrawn() throws {
        let s = try Studio()
        s.keep("window-empty")
        for m in Self.marks() { s.editor.step { s.editor.insert(m) } }
        func choose(_ kind: Mark.Kind) { s.editor.choose(s.editor.marks.filter { $0.kind == kind }.prefix(1).map(\.id)) }
        choose(.arrow)
        s.keep("window-arrow")
        choose(.text)
        s.keep("window-text", isDark: true)
        choose(.panel)
        s.keep("window-panel")
        choose(.ellipse)
        s.editor.setLocked(true, [s.editor.marks[0].id])
        s.editor.setHidden(true, [s.editor.marks[1].id])
        choose(.ellipse)
        s.keep("window-ellipse", isDark: true)
        s.editor.pick(.adjust)
        for kind in Adjustments.kinds.prefix(5) {
            var step = s.editor.drawing.adjustments[kind]
            step.isEnabled = true
            if kind == .exposure { step.params["stops"] = .number(0.7) }
            if kind == .grayscale { continue }
            s.editor.step { s.editor.setAdjustment(step) }
        }
        s.wait { !s.session.isAdjusting }
        s.keep("window-adjust")
        s.key("\t", code: 48)
        s.keep("window-wide", isDark: true)
    }

    /// While a mark is dragged its blurred areas are layers of their own: they have to look as in the copy.
    func testABlurredAreaLooksTheSameWhileAMarkMovesBelow() throws {
        let s = try Studio(isOpaque: true)
        for var m in Self.marks() {
            if m.kind == .panel { m.center = CGPoint(x: 0.55, y: 0.42); m.angle = 20 }
            if m.kind == .pill { m.center = CGPoint(x: 0.72, y: 0.3); m.angle = -15 }
            s.editor.step { s.editor.insert(m) }
        }
        // Only a mark that is chosen moves with a drag: anywhere else the tool draws.
        s.editor.choose(s.editor.marks.filter { $0.kind == .ellipse }.map(\.id))
        s.drag(CGPoint(x: 0.5, y: 0.3), CGPoint(x: 0.53, y: 0.31), [.command], isHeld: true)
        XCTAssertTrue(s.editor.isChanging)
        XCTAssertEqual(s.editor.chosen.map(\.kind), [.ellipse])
        s.settle()
        s.keep("window-moving")
        let seen = s.seen(), photo = s.session.photo!
        let canvas = Canvas(around: CGRect(origin: .zero, size: photo.frame), scale: CGFloat(seen.width) / photo.frame.width, space: photo.space)!
        let painter = Painter(photo: photo, pictures: s.editor.pictures)
        painter.drawPhoto(on: canvas)
        painter.draw(s.editor.marks, on: canvas)
        let drawn = canvas.context.makeImage()!
        XCTAssertEqual([seen.width, seen.height], [drawn.width, drawn.height])
        // The frame and the handles of the mark that moves are seen in the window only.
        let difference = Studio.difference(seen, drawn)
        print("MOVING difference", difference)
        XCTAssertLessThan(difference, 1)
    }

    private static func marks() -> [Mark] {
        func box(_ kind: Mark.Kind, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ words: String = "", _ change: (inout Look) -> Void = { _ in }) -> Mark {
            var m = Mark(kind, look: .standard(kind.family), center: CGPoint(x: x, y: y), size: CGSize(width: w, height: h), words: words)
            change(&m.look)
            m.settle()
            return m
        }
        var arrow = Mark(.arrow, look: .standard(.shape), points: [CGPoint(x: 0.8, y: 0.15), CGPoint(x: 0.57, y: 0.25)])
        arrow.bend = CGPoint(x: 0.66, y: 0.16)
        return [Mark(.line, look: .standard(.shape), points: [CGPoint(x: 0.08, y: 0.1), CGPoint(x: 0.3, y: 0.14)]),
                Mark(.freehand, look: .standard(.shape), points: (0...40).map { CGPoint(x: 0.08 + CGFloat($0) * 0.006, y: 0.25 + 0.03 * sin(CGFloat($0) / 4)) }),
                box(.ellipse, 0.55, 0.34, 0.2, 0.14, "Vela") { $0.width = 0.005 },
                box(.panel, 0.2, 0.53, 0.28, 0.16, "Rientro previsto\nalle 19:40"), arrow,
                box(.text, 0.35, 0.07, 0, 0, "Vento di nord-ovest\nforza 4") { $0.face = "Grandstander"; $0.isBold = true; $0.size = 0.042; $0.hasGround = true },
                box(.pill, 0.78, 0.56, 0.31, 0.079, "Rotta consigliata")]
    }
}
