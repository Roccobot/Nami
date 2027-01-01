import XCTest
import CoreGraphics
import CoreText
import NamiConvertCore
@testable import NamiAnnotateCore

final class ModelTests: XCTestCase {
    private func box(_ kind: Mark.Kind = .rectangle, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Mark {
        Mark(kind, look: .standard(kind.family), center: CGPoint(x: x, y: y), size: CGSize(width: w, height: h))
    }

    private func editor(_ marks: [Mark] = []) -> Editor {
        let e = Editor(frame: CGSize(width: 1, height: 0.6))
        e.scale = 1000
        e.step { marks.forEach { e.insert($0) } }
        return e
    }

    private func drag(_ e: Editor, _ a: CGPoint, _ b: CGPoint, _ keys: Modifiers = []) {
        e.press(at: a, keys)
        e.drag(to: a.middle(b), keys)
        e.drag(to: b, keys)
        e.release()
    }

    // MARK: Geometry

    func testATurnedBoxKeepsItsSidesOnAPictureThatIsNotSquare() {
        var m = box(.rectangle, 0.5, 0.3, 0.4, 0.1)
        m.angle = 90
        let c = m.corners
        XCTAssertEqual(c[0].distance(to: c[1]), 0.4, accuracy: 1e-9)
        XCTAssertEqual(c[1].distance(to: c[2]), 0.1, accuracy: 1e-9)
        XCTAssertEqual(m.extent.width, 0.1 + m.look.width, accuracy: 1e-9)
        XCTAssertEqual(m.extent.height, 0.4 + m.look.width, accuracy: 1e-9)
    }

    func testAnArrowPassesThroughItsBendAndComesBackStraight() {
        var m = Mark(.arrow, look: .standard(.shape), points: [CGPoint(x: 0.1, y: 0.3), CGPoint(x: 0.9, y: 0.3)])
        m = m.bent(to: CGPoint(x: 0.5, y: 0.1))
        XCTAssertEqual(m.shaft[Shaft.steps / 2].distance(to: CGPoint(x: 0.5, y: 0.1)), 0, accuracy: 1e-9)
        // Within 4% of the length the arrow is straight again.
        XCTAssertNil(m.bent(to: CGPoint(x: 0.5, y: 0.3 + 0.039 * 0.8)).bend)
        XCTAssertNotNil(m.bent(to: CGPoint(x: 0.5, y: 0.3 + 0.041 * 0.8)).bend)
    }

    func testTheShaftIsSolidNearTheTip() {
        let m = Mark(.arrow, look: .standard(.shape), points: [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0)])
        let head = Head(shaft: m.shaft, width: 0.01), cut = Shaft.cut(m.shaft, at: head.solid)
        XCTAssertEqual(cut.near.first, CGPoint(x: 0.5, y: 0))
        XCTAssertEqual(cut.at.x, 0.5 - head.solid, accuracy: 1e-9)
        XCTAssertEqual(cut.far?.last, CGPoint(x: 0, y: 0))
        XCTAssertNil(Shaft.cut([CGPoint(x: 0, y: 0), CGPoint(x: 0.01, y: 0)], at: 0.05).far)
    }

    func testAShortArrowHasNoHandleHalfway() {
        let m = Mark(.arrow, look: .standard(.shape), points: [.zero, CGPoint(x: 0.1, y: 0)])
        XCTAssertEqual(m.handles(scale: 590).count, 2)
        XCTAssertEqual(m.handles(scale: 610).count, 3)
    }

    func testAnEmptyShapeIsTakenOnlyNearItsLine() {
        var m = box(.rectangle, 0.5, 0.3, 0.4, 0.3)
        XCTAssertTrue(m.isHit(CGPoint(x: 0.5, y: 0.3), reach: 0.018))
        m.look.fill = nil
        XCTAssertFalse(m.isHit(CGPoint(x: 0.5, y: 0.3), reach: 0.018))
        XCTAssertTrue(m.isHit(CGPoint(x: 0.3, y: 0.3), reach: 0.018))
    }

    // MARK: Snapping

    func testAMarkRestsOnTheEdgeWithAllItsLine() {
        let m = box(.rectangle, 0.3, 0.3, 0.2, 0.1), e = editor([m])
        e.choose([m.id])
        drag(e, CGPoint(x: 0.3, y: 0.3), CGPoint(x: 0.3 - 0.19, y: 0.3))
        XCTAssertEqual(e.marks[0].extent.minX, 0, accuracy: 1e-9)
        XCTAssertTrue(e.guides.isEmpty, "the guides go away at the release")
    }

    func testCommandHoldsTheSnapping() {
        let m = box(.rectangle, 0.3, 0.2, 0.2, 0.1), e = editor([m])
        e.choose([m.id])
        drag(e, CGPoint(x: 0.3, y: 0.2), CGPoint(x: 0.11, y: 0.2), .command)
        XCTAssertEqual(e.marks[0].center.x, 0.11, accuracy: 1e-9)
    }

    func testTheDistanceIsTheSameOnTheScreenAtAnyZoom() {
        for scale in [200, 1000, 5000] as [CGFloat] {
            var near = Snapper(frame: CGSize(width: 1, height: 0.6), others: [], scale: scale), far = near
            XCTAssertEqual(near.edge(.vertical, 7.9 / scale, sign: -1, half: 0), 0, accuracy: 1e-12)
            XCTAssertEqual(far.edge(.vertical, 8.1 / scale, sign: -1, half: 0), 8.1 / scale, accuracy: 1e-12)
        }
    }

    func testTheEdgeOfThePictureWinsATie() {
        var s = Snapper(frame: CGSize(width: 1, height: 0.6), others: [CGRect(x: 0.008, y: 0.2, width: 0.2, height: 0.1)], scale: 1000)
        XCTAssertEqual(s.edge(.vertical, 0.004, sign: -1, half: 0), 0, accuracy: 1e-12)
    }

    func testALineComesToTheHorizontalWithinFiveDegrees() {
        let e = editor()
        e.pick(.line)
        drag(e, CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.6, y: 0.2 + 0.4 * tan(4.5 * .pi / 180)))
        XCTAssertEqual(e.marks[0].points[1].y, e.marks[0].points[0].y, accuracy: 1e-9)
        e.pick(.line)
        drag(e, CGPoint(x: 0.2, y: 0.4), CGPoint(x: 0.6, y: 0.4 + 0.4 * tan(6 * .pi / 180)))
        XCTAssertGreaterThan(e.marks[1].points[1].y, 0.43)
    }

    func testAnAngleCatchesTheEighthsOfATurn() {
        XCTAssertEqual(Snapper.turn(49, steps: false, isFree: false), 45)
        XCTAssertEqual(Snapper.turn(51, steps: false, isFree: false), 51)
        XCTAssertEqual(Snapper.turn(49, steps: false, isFree: true), 49)
        XCTAssertEqual(Snapper.turn(200, steps: false, isFree: true), -160)
    }

    func testOneMarkLinesUpWithThePictureAndMoreWithEachOther() {
        let a = box(.rectangle, 0.3, 0.2, 0.2, 0.1), b = box(.ellipse, 0.6, 0.4, 0.1, 0.1), e = editor([a, b])
        e.choose([a.id])
        e.align(.right)
        XCTAssertEqual(e.marks[0].extent.maxX, 1, accuracy: 1e-9)
        e.undo()
        e.choose([a.id, b.id])
        e.align(.left)
        XCTAssertEqual(e.marks[1].extent.minX, e.marks[0].extent.minX, accuracy: 1e-9)
        XCTAssertEqual(e.marks[0].center, a.center)
    }

    // MARK: Editor

    func testShiftMakesASquareAndOptionDrawsFromTheCenter() {
        let e = editor()
        e.pick(.rectangle)
        drag(e, CGPoint(x: 0.3, y: 0.2), CGPoint(x: 0.5, y: 0.25), .shift)
        XCTAssertEqual(e.marks[0].size.width, e.marks[0].size.height, accuracy: 1e-9)
        e.pick(.ellipse)
        drag(e, CGPoint(x: 0.7, y: 0.45), CGPoint(x: 0.78, y: 0.5), [.option, .command])
        XCTAssertEqual(e.marks[1].center, CGPoint(x: 0.7, y: 0.45))
        XCTAssertEqual(e.marks[1].size.width, 0.16, accuracy: 1e-9)
    }

    func testAnOptionDragLeavesATwin() {
        let m = box(.rectangle, 0.3, 0.3, 0.1, 0.1), e = editor([m])
        e.choose([m.id])
        drag(e, m.center, CGPoint(x: 0.7, y: 0.3), .option)
        XCTAssertEqual(e.marks.count, 2)
        XCTAssertEqual(e.marks[0].center, m.center)
        XCTAssertEqual(e.marks[1].center.x, 0.7, accuracy: 0.009)
        e.undo()
        XCTAssertEqual(e.marks, [m])
    }

    func testADragIsOneStepAndRedoBringsItBack() {
        let m = box(.rectangle, 0.3, 0.3, 0.1, 0.1), e = editor([m])
        e.choose([m.id])
        drag(e, m.center, CGPoint(x: 0.64, y: 0.21))
        let moved = e.marks
        e.undo()
        XCTAssertEqual(e.marks, [m])
        e.redo()
        XCTAssertEqual(e.marks, moved)
        XCTAssertFalse(e.canRedo)
    }

    func testASliderIsOneStepAndItsValueStaysForTheNextMark() {
        let m = box(.rectangle, 0.3, 0.3, 0.1, 0.1), e = editor([m])
        e.choose([m.id])
        e.begin()
        for w in [0.011, 0.015, 0.02] as [CGFloat] { e.setLook { $0.width = w } }
        e.commit()
        XCTAssertEqual(e.marks[0].look.width, 0.02)
        XCTAssertEqual(e.looks[.shape]?.width, 0.02)
        e.undo()
        XCTAssertEqual(e.marks[0].look.width, 0.01)
        XCTAssertEqual(e.looks[.shape]?.width, 0.02, "the values of a tool are not in the history")
    }

    func testHiddenAndLockedMarksAreNotTaken() {
        let a = box(.rectangle, 0.3, 0.3, 0.2, 0.2), b = box(.rectangle, 0.3, 0.3, 0.1, 0.1), e = editor([a, b])
        e.pick(.select)
        XCTAssertEqual(e.topMark(at: a.center)?.id, b.id)
        e.setHidden(true, [b.id])
        XCTAssertEqual(e.topMark(at: a.center)?.id, a.id)
        e.setLocked(true, [a.id])
        XCTAssertNil(e.topMark(at: a.center))
        e.choose([a.id])
        e.step { e.setLook { $0.width = 0.03 } }
        e.remove()
        XCTAssertEqual(e.marks.count, 2)
        XCTAssertEqual(e.marks[0].look.width, 0.01, "a locked mark does not change")
    }

    func testTheOrderOfTheMarks() {
        let list = (0..<4).map { box(.rectangle, 0.2 + 0.1 * CGFloat($0), 0.3, 0.05, 0.05) }, e = editor(list)
        func order() -> [Int] { e.marks.map { m in list.firstIndex { $0.id == m.id }! } }
        e.choose([list[1].id])
        e.reorder(.front); XCTAssertEqual(order(), [0, 2, 3, 1])
        e.reorder(.backward); XCTAssertEqual(order(), [0, 2, 1, 3])
        e.reorder(.back); XCTAssertEqual(order(), [1, 0, 2, 3])
        e.reorder(.forward); XCTAssertEqual(order(), [0, 1, 2, 3])
        e.move(list[0].id, to: 2); XCTAssertEqual(order(), [1, 2, 0, 3])
        e.choose([list[1].id, list[2].id])
        e.reorder(.forward); XCTAssertEqual(order(), [0, 1, 2, 3])
    }

    func testATextLeftEmptyGoesAwayWithoutAStep() {
        let e = editor()
        e.pick(.text)
        e.press(at: CGPoint(x: 0.5, y: 0.3)); e.release()
        XCTAssertNotNil(e.typing)
        e.endTyping()
        XCTAssertTrue(e.marks.isEmpty)
        XCTAssertFalse(e.isDirty)
    }

    func testWordsAndTheirTextAreOneStep() {
        let e = editor()
        e.pick(.text)
        e.press(at: CGPoint(x: 0.5, y: 0.3)); e.release()
        for w in ["V", "Ve", "Vento "] { e.type(w) }
        e.endTyping()
        XCTAssertEqual(e.marks.first?.words, "Vento")
        XCTAssertTrue(e.isDirty)
        e.undo()
        XCTAssertTrue(e.marks.isEmpty)
    }

    func testAStyleIsCopiedBetweenKinds() {
        var line = Mark(.line, look: .standard(.shape), points: [CGPoint(x: 0.1, y: 0.1), CGPoint(x: 0.2, y: 0.5)])
        line.look.ink = Palette.inks[5]
        line.look.width = 0.02
        let r = box(.rectangle, 0.6, 0.3, 0.2, 0.2), e = editor([line, r])
        e.choose([line.id]); e.copyStyle()
        e.choose([r.id]); e.pasteStyle()
        XCTAssertEqual(e.marks[1].look.ink, Palette.inks[5])
        XCTAssertEqual(e.marks[1].look.width, 0.02)
    }

    func testMarksGoToAnotherWindow() throws {
        let a = editor([box(.rectangle, 0.6, 0.3, 0.2, 0.2)]), b = editor()
        a.chooseAll()
        XCTAssertTrue(b.paste(try XCTUnwrap(a.clip())))
        XCTAssertEqual(b.marks.first?.center, a.marks[0].center)
        XCTAssertNotEqual(b.marks.first?.id, a.marks[0].id)
        XCTAssertTrue(b.paste(try XCTUnwrap(a.clip())))
        XCTAssertNotEqual(b.marks[0].center, b.marks[1].center, "a second copy is beside the first")
    }

    // MARK: Words

    func testWordsBreakAtTheSamePlacesAtAnySize() {
        let words = "Rientro previsto alle 19:40 dal porto vecchio", look = Look.standard(.panel)
        let lines = [0.01, 0.05, 0.4].map { s in Lettering(words, look: look, size: s, room: s * 9).lines.map(\.text) }
        XCTAssertGreaterThan(lines[0].count, 1)
        XCTAssertEqual(lines[0], lines[1])
        XCTAssertEqual(lines[1], lines[2])
    }

    func testEveryFontOfTheModuleIsThere() {
        for face in Faces.own {
            let cut = Faces.cut(face, bold: true, italic: false, size: 100), plain = Faces.cut(face, bold: false, italic: false, size: 100)
            XCTAssertTrue((CTFontCopyFamilyName(cut.font) as String).hasPrefix(face.components(separatedBy: " ")[0]), "\(face): \(CTFontCopyFamilyName(cut.font))")
            if !cut.needsBold {
                let word = "Nami e il mare", a = Lettering(word, look: { var l = Look(); l.face = face; return l }(), size: 0.1)
                let b = Lettering(word, look: { var l = Look(); l.face = face; l.isBold = true; return l }(), size: 0.1)
                XCTAssertNotEqual(a.width, b.width, accuracy: 1e-5, "\(face) has no bold")
            }
            XCTAssertFalse(plain.needsBold)
        }
    }

    func testWordsFillTheirShape() throws {
        var m = box(.rectangle, 0.5, 0.3, 0.4, 0.2)
        m.words = "Rotta consigliata"
        m.settle()
        XCTAssertEqual(m.size.height, 0.2)
        let l = try XCTUnwrap(m.lettering)
        XCTAssertLessThanOrEqual(l.width, m.wordsRoom.width * 1.001)
        XCTAssertGreaterThan(l.size, 0.05)
        m.words = String(repeating: "Molte parole che non ci stanno. ", count: 20)
        m.size = CGSize(width: 0.2, height: 0.05)
        m.center = CGPoint(x: 0.5, y: 0.1)
        m.settle()
        XCTAssertGreaterThan(m.size.height, 0.05)
        XCTAssertEqual(m.center.y - m.size.height / 2, 0.075, accuracy: 1e-9, "it grows downwards")
        XCTAssertEqual(try XCTUnwrap(m.lettering).size, Look.leastLetters, accuracy: 0.001)
    }

    func testATextKeepsItsBoxWhenItsFontChanges() {
        var m = Mark(.text, look: .standard(.text), center: CGPoint(x: 0.5, y: 0.3), words: "Vento di nord-ovest")
        m.settle()
        let e = editor([m])
        e.choose([m.id])
        e.step { e.setLook(refits: true) { $0.face = "Comfortaa"; $0.isBold = true } }
        XCTAssertLessThanOrEqual(e.marks[0].size.width, m.size.width * 1.01)
        XCTAssertLessThanOrEqual(e.marks[0].size.height, m.size.height * 1.01)
        XCTAssertNotEqual(e.marks[0].look.size, m.look.size)
        e.step { e.setLook(refits: true) { $0.face = "Roboto"; $0.isBold = false } }
        XCTAssertEqual(e.marks[0].look.size, m.look.size, accuracy: 0.001, "the first font has its size again")
    }

    func testAFontThatIsNotHereGivesWay() {
        let cut = Faces.cut("Un carattere che non esiste", bold: false, italic: false, size: 20)
        XCTAssertEqual(CTFontCopyFamilyName(cut.font) as String, "Roboto")
    }

    // MARK: Colors, styles

    func testWordsOfAShapeCanAlwaysBeRead() {
        for ink in Palette.inks {
            for ground in [Ink.white, .black, Ink(0x808080), Ink(0xFF4C3F)] {
                XCTAssertGreaterThanOrEqual(ink.readable(on: ground).contrast(with: ground), Ink.readableContrast)
            }
        }
        XCTAssertEqual(Ink.white.onStrip(Palette.grounds[0]), .white)
    }

    func testLightnessComesBackToTheColor() {
        for ink in Palette.inks { XCTAssertEqual(ink.lit(0), ink) }
        XCTAssertGreaterThan(Palette.inks[0].lit(0.5).luminance, Palette.inks[0].luminance)
        XCTAssertLessThan(Palette.inks[0].lit(-0.5).luminance, Palette.inks[0].luminance)
    }

    func testStylesStayAndTheFirstIsNotRemoved() throws {
        let name = "NamiAnnotateTests.\(UUID().uuidString)", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let shelf = StyleShelf(defaults: defaults), count = shelf.styles(.shape).count
        shelf.remove(at: 0, from: .shape)
        XCTAssertEqual(shelf.styles(.shape).count, count)
        var look = Look.standard(.shape)
        look.ink = Palette.inks[7]
        shelf.add(look, to: .shape)
        shelf.add(look, to: .shape)
        let again = StyleShelf(defaults: defaults)
        XCTAssertEqual(again.styles(.shape).count, count + 1)
        XCTAssertEqual(again.styles(.shape).last?.ink, Palette.inks[7])
        again.remove(at: count, from: .shape)
        XCTAssertEqual(StyleShelf(defaults: defaults).styles(.shape).count, count)
    }

    func testTheModulesHaveAFixedOrderAndOneStep() {
        let e = editor()
        var noise = e.drawing.adjustments[.addNoise], light = e.drawing.adjustments[.exposure]
        noise.isEnabled = true; light.isEnabled = true
        e.step { e.setAdjustment(noise); e.setAdjustment(light) }
        XCTAssertEqual(e.drawing.adjustments.active.map(\.kind), [.exposure, .addNoise])
        XCTAssertTrue(e.isDirty)
        e.undo()
        XCTAssertTrue(e.drawing.adjustments.active.isEmpty)
        XCTAssertFalse(e.isDirty)
    }

    func testAMarkSurvivesItsFile() throws {
        var m = box(.ellipse, 0.5, 0.3, 0.2, 0.1)
        m.words = "Sì"
        m.angle = 30
        XCTAssertEqual(try JSONDecoder().decode(Mark.self, from: JSONEncoder().encode(m)), m)
    }
}
