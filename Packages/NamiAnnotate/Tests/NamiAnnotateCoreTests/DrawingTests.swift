import XCTest
import CoreGraphics
@testable import NamiAnnotateCore

final class DrawingTests: XCTestCase {
    func testTheDrawingIsTheSameAtAnySize() {
        let photo = Photo(Sample.photo(3000, 2000)), marks = Sample.marks()
        let small = Sample.drawn(marks, on: photo, side: 1000), large = Sample.drawn(marks, on: photo, side: 3000)
        Sample.keep(large, "marks")
        XCTAssertLessThan(Sample.difference(small, Sample.scaled(large, small.width, small.height)), 1.5)
    }

    func testAnOpacityIsOfTheWholeMark() {
        // The head, the shaft and a line that goes over itself have the same color everywhere.
        let photo = Photo(Sample.photo(1000, 600))
        var look = Look.standard(.shape)
        look.ink = .black; look.alpha = 0.5; look.width = 0.03; look.isDashed = false
        let white = CGContext(data: nil, width: 1000, height: 600, bitsPerComponent: 8, bytesPerRow: 0, space: Sample.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        white.setFillColor(.white); white.fill(CGRect(x: 0, y: 0, width: 1000, height: 600))
        let plain = Photo(white.makeImage()!)
        XCTAssertFalse(plain.hasAlpha)
        XCTAssertTrue(photo.hasAlpha)
        for m in [Mark(.arrow, look: look, points: [CGPoint(x: 0.1, y: 0.3), CGPoint(x: 0.8, y: 0.3)]),
                  Mark(.freehand, look: look, points: [CGPoint(x: 0.2, y: 0.1), CGPoint(x: 0.8, y: 0.5), CGPoint(x: 0.8, y: 0.1), CGPoint(x: 0.2, y: 0.5)])] {
            let b = Sample.bytes(Sample.drawn([m], on: plain, side: 1000))
            XCTAssertGreaterThanOrEqual(stride(from: 0, to: b.count, by: 4).map { b[$0] }.min()!, 126, "\(m.kind)")
        }
    }

    func testAPanelBlursTheMarksUnderIt() {
        let photo = Photo(Sample.photo(1000, 600))
        var bar = Sample.mark(.rectangle, 0.5, 0.3, 0.02, 0.5) { $0.fill = .black; $0.fillAlpha = 1; $0.ink = .black; $0.isDashed = false; $0.alpha = 1 }
        bar.words = ""
        let panel = Sample.mark(.panel, 0.5, 0.3, 0.3, 0.3)
        let under = Sample.pixel(Sample.drawn([bar, panel], on: photo, side: 1000), 500, 300)
        let over = Sample.pixel(Sample.drawn([panel, bar], on: photo, side: 1000), 500, 300)
        XCTAssertLessThan(over[0], 5)
        XCTAssertGreaterThan(under[0], 60)
    }

    func testABlurDoesNotChangeAFlatColorNorItsEdges() {
        let c = CGContext(data: nil, width: 900, height: 600, bitsPerComponent: 8, bytesPerRow: 0, space: Sample.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(Ink(0x6496C8).color()); c.fill(CGRect(x: 0, y: 0, width: 900, height: 600))
        // A panel beyond the edges of the picture, at several radiuses.
        for blur in [0.005, 0.1, 0.25] as [CGFloat] {
            let panel = Sample.mark(.panel, 0.05, 0.05, 0.6, 0.5) { $0.blur = blur }
            let b = Sample.bytes(Sample.drawn([panel], on: Photo(c.makeImage()!), side: 900))
            for i in stride(from: 0, to: b.count, by: 4) where abs(Int(b[i]) - 100) > 1 || abs(Int(b[i + 1]) - 150) > 1 || abs(Int(b[i + 2]) - 200) > 1 || b[i + 3] != 255 {
                return XCTFail("blur \(blur), pixel \(i / 4 % 900), \(i / 4 / 900): \(b[i..<i + 4])")
            }
        }
    }

    func testABlurOnAPictureWithHolesHidesTheSharpOne() {
        let photo = Photo(Sample.photo(1000, 600, hole: true)), panel = Sample.mark(.panel, 0.4, 0.3, 0.3, 0.3)
        let edge = Sample.pixel(Sample.drawn([panel], on: photo, side: 1000), 398, 300)
        XCTAssertLessThan(edge[3], 200, "the sharp picture is opaque here, the blurred one is not")
        XCTAssertGreaterThan(edge[3], 60)
    }

    func testTheSceneIsWhatThePainterDraws() {
        let photo = Photo(Self.opaque(1500, 1000)), marks = Sample.marks(), scene = Scene(photo: photo, pictures: Pictures())
        let view = Viewport(scale: 1500, region: CGRect(origin: .zero, size: photo.frame)), whole = Sample.drawn(marks, on: photo, side: 1500)
        for active in [[], [marks[1].id], [marks[0].id, marks[5].id], marks.map(\.id)] as [[UUID]] {
            XCTAssertLessThan(Sample.difference(Self.flat(scene.draw(marks, active: Set(active), in: view), photo, view), whole), 0.1)
        }
    }

    func testAMarkThatMovesKeepsItsImage() {
        let photo = Photo(Self.opaque(1500, 1000)), scene = Scene(photo: photo, pictures: Pictures())
        let view = Viewport(scale: 1500, region: CGRect(origin: .zero, size: photo.frame))
        var marks = Sample.marks()
        let i = 5, active: Set<UUID> = [marks[i].id]
        let before = scene.draw(marks, active: active, in: view).sheets.map(\.image)
        marks[i].move(by: CGPoint(x: 0.02, y: 0.03))
        let after = scene.draw(marks, active: active, in: view)
        XCTAssertEqual(before.filter { a in after.sheets.contains { $0.image === a } }.count, before.count)
        XCTAssertLessThan(Sample.difference(Self.flat(after, photo, view), Sample.drawn(marks, on: photo, side: 1500)), 0.25)
    }

    func testAMarkDraggedInManyStepsIsUnderThePointer() {
        let photo = Photo(Self.opaque(1500, 1000)), scene = Scene(photo: photo, pictures: Pictures())
        let view = Viewport(scale: 1500, region: CGRect(origin: .zero, size: photo.frame))
        var marks = Sample.marks()
        let i = 5, active: Set<UUID> = [marks[i].id], start = marks[i]
        _ = scene.draw(marks, active: active, in: view)
        // Steps of less than a pixel count too.
        for _ in 0..<60 {
            marks[i].move(by: CGPoint(x: 0.4 / 1500, y: 0.7 / 1500))
            _ = scene.draw(marks, active: active, in: view)
        }
        let after = scene.draw(marks, active: active, in: view)
        XCTAssertLessThan(Sample.difference(Self.flat(after, photo, view), Sample.drawn(marks, on: photo, side: 1500)), 0.25)
        marks[i] = start
        let back = scene.draw(marks, active: active, in: view)
        XCTAssertLessThan(Sample.difference(Self.flat(back, photo, view), Sample.drawn(marks, on: photo, side: 1500)), 0.1)
    }

    func testWhatIsOnABlurredAreaStaysWhileAMarkMovesBelow() {
        let photo = Photo(Self.opaque(1500, 1000)), scene = Scene(photo: photo, pictures: Pictures())
        let view = Viewport(scale: 1500, region: CGRect(origin: .zero, size: photo.frame))
        var marks = [Sample.mark(.rectangle, 0.4, 0.3, 0.2, 0.1), Sample.mark(.panel, 0.5, 0.3, 0.3, 0.3, words: "Sotto vetro") { $0.tint = Palette.pills[2] }]
        let active: Set<UUID> = [marks[0].id], before = scene.draw(marks, active: active, in: view).sheets
        marks[0].move(by: CGPoint(x: 0.05, y: 0.02))
        let after = scene.draw(marks, active: active, in: view)
        XCTAssertEqual(before.map { $0.outline != nil }, [false, true, false])
        XCTAssertEqual(after.sheets.map { $0.outline != nil }, [false, true, false])
        XCTAssertFalse(before[1].image === after.sheets[1].image, "the blur follows what is below")
        XCTAssertTrue(before[2].image === after.sheets[2].image, "the words do not change")
        XCTAssertLessThan(before[1].image.width, 200)
        XCTAssertLessThan(Sample.difference(Self.flat(after, photo, view), Sample.drawn(marks, on: photo, side: 1500)), 0.1)
    }

    func testAPictureWithHolesIsDrawnWithItsMarksOnlyWhenTheyRest() {
        let photo = Photo(Sample.photo(1000, 600, hole: true)), scene = Scene(photo: photo, pictures: Pictures())
        let view = Viewport(scale: 1000, region: CGRect(origin: .zero, size: photo.frame))
        let marks = [Sample.mark(.rectangle, 0.2, 0.3, 0.2, 0.1), Sample.mark(.panel, 0.4, 0.3, 0.3, 0.3)], active: Set<UUID> = [marks[0].id]
        XCTAssertFalse(scene.draw(marks, active: active, in: view, isMoving: true).hasPhoto)
        let rest = scene.draw(marks, active: active, in: view)
        XCTAssertTrue(rest.hasPhoto)
        XCTAssertLessThan(Sample.difference(Self.flat(rest, photo, view), Sample.drawn(marks, on: photo, side: 1000)), 0.1)
    }

    func testAnImageWithHolesHasALineAroundWhatIsSeen() {
        let c = CGContext(data: nil, width: 300, height: 300, bitsPerComponent: 8, bytesPerRow: 0, space: Sample.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(.white); c.fillEllipse(in: CGRect(x: 50, y: 50, width: 200, height: 200))
        let pictures = Pictures(), photo = Photo(Self.opaque(1000, 600))
        var m = Sample.mark(.image, 0.5, 0.3, 0.3, 0.3) { $0.hasEdge = true; $0.width = 0.01; $0.ink = Ink(0xFF0000) }
        m.picture = pictures.add(c.makeImage()!)
        let image = Sample.drawn([m], on: photo, side: 1000, pictures: pictures)
        Sample.keep(image, "outline")
        XCTAssertEqual(Sample.pixel(image, 500, 300), [255, 255, 255, 255])
        // The circle ends 100 pixels from the middle, and the line takes the 10 after it.
        XCTAssertEqual(Sample.pixel(image, 605, 300), [255, 0, 0, 255])
        XCTAssertNotEqual(Sample.pixel(image, 614, 300), [255, 0, 0, 255])
        var half = m
        half.crop = CGRect(x: 0, y: 0, width: 0.5, height: 1)
        half.size.width = 0.15
        half.center.x = 0.425
        let cropped = Sample.drawn([half], on: photo, side: 1000, pictures: pictures)
        XCTAssertEqual(Sample.pixel(cropped, 505, 300), [255, 0, 0, 255], "the line follows the crop")
        XCTAssertEqual(Sample.pixel(cropped, 450, 300), [255, 255, 255, 255])
    }

    func testAHiddenMarkIsNotDrawn() {
        let photo = Photo(Self.opaque(600, 400))
        var m = Sample.mark(.rectangle, 0.5, 0.3, 0.3, 0.3)
        m.isHidden = true
        XCTAssertEqual(Sample.difference(Sample.drawn([m], on: photo, side: 600), Sample.drawn([], on: photo, side: 600)), 0)
        XCTAssertNil(Finish.overlay([m], pictures: Pictures(), tones: photo.tones))
    }

    // MARK: Speed

    func testFiftyMarksAndThreePanelsFollowThePointer() {
        let photo = Photo(Self.opaque(8000, 6000)), scene = Scene(photo: photo, pictures: Pictures())
        var marks: [Mark] = []
        for i in 0..<47 {
            let x = 0.08 + CGFloat(i % 8) * 0.12, y = 0.07 + CGFloat(i / 8) * 0.12
            switch i % 4 {
            case 0: marks.append(Sample.mark(.rectangle, x, y, 0.1, 0.07, words: "Nota \(i)"))
            case 1: marks.append(Sample.mark(.ellipse, x, y, 0.1, 0.07))
            case 2: marks.append(Sample.mark(.text, x, y, 0, 0, words: "Testo \(i)") { $0.size = 0.02; $0.hasGround = true })
            default: marks.append(Mark(.arrow, look: .standard(.shape), points: [CGPoint(x: x, y: y), CGPoint(x: x + 0.08, y: y + 0.05)]))
            }
        }
        for (i, x) in ([0.25, 0.5, 0.75] as [CGFloat]).enumerated() { marks.insert(Sample.mark(.panel, x, 0.4, 0.3, 0.3, words: "Pannello"), at: 20 + i * 12) }
        XCTAssertEqual(marks.count, 50)
        // A window of 2560 x 1440 points on a Retina screen, with the picture fitted.
        let view = Viewport(scale: 3600, region: CGRect(origin: .zero, size: photo.frame)), i = 0, active: Set<UUID> = [marks[i].id]
        func clock(_ work: () -> Void) -> Double { let t = CFAbsoluteTimeGetCurrent(); work(); return (CFAbsoluteTimeGetCurrent() - t) * 1000 }
        let first = clock { _ = scene.draw(marks, active: active, in: view) }
        var frames: [Double] = []
        for step in 0..<60 {
            marks[i].move(by: CGPoint(x: 0.008, y: step % 2 == 0 ? 0.006 : 0.004))
            frames.append(clock { _ = scene.draw(marks, active: active, in: view) })
        }
        frames.sort()
        print(String(format: "SPEED first %.1f ms, drag median %.2f ms, 95th %.2f ms, worst %.2f ms", first, frames[30], frames[56], frames[59]))
    }

    // MARK: Support

    static func opaque(_ width: Int, _ height: Int) -> CGImage {
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: Sample.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.draw(Sample.photo(width, height), in: CGRect(x: 0, y: 0, width: width, height: height))
        return c.makeImage()!
    }

    /// The sheets of a scene over the picture, as the screen has them.
    static func flat(_ result: Scene.Result, _ photo: Photo, _ view: Viewport) -> CGImage {
        let canvas = Canvas(around: view.region, scale: view.scale, space: photo.space)!
        if !result.hasPhoto { Painter(photo: photo, pictures: Pictures()).drawPhoto(on: canvas) }
        for s in result.sheets {
            canvas.context.saveGState()
            if let outline = s.outline {
                canvas.context.addPath(outline)
                canvas.context.clip()
                canvas.context.interpolationQuality = .low
            }
            canvas.context.put(s.image, in: s.rect)
            canvas.context.restoreGState()
        }
        return canvas.context.makeImage()!
    }
}
