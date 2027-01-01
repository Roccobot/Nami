import XCTest
import AppKit
@testable import NamiConvertUI

/// The view that shows the picture of the preview: what is on it, and how long a movement takes.
final class PictureCanvasTests: XCTestCase {
    private func wait(_ what: String, timeout: TimeInterval = 10, until done: () -> Bool) {
        let end = Date(timeIntervalSinceNow: timeout)
        while !done(), Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
        XCTAssertTrue(done(), what)
    }

    /// Four quarters of a color each: red and green above, blue and white below.
    private func quarters(_ w: Int, _ h: Int, info: CGImageAlphaInfo = .premultipliedLast) throws -> CGImage {
        let c = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info.rawValue))
        let quarters: [(CGFloat, CGFloat, CGColor)] = [(0, 0.5, CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)), (0.5, 0.5, CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)),
                                                       (0, 0, CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)), (0.5, 0, CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))]
        for (x, y, color) in quarters {
            c.setFillColor(color)
            c.fill(CGRect(x: x * CGFloat(w), y: y * CGFloat(h), width: CGFloat(w) / 2, height: CGFloat(h) / 2))
        }
        return try XCTUnwrap(c.makeImage())
    }

    /// What the canvas shows, from the top left.
    private func pixels(_ canvas: PictureCanvas) throws -> (at: (CGFloat, CGFloat) -> [Int], width: Int) {
        let w = Int(canvas.bounds.width), h = Int(canvas.bounds.height)
        let c = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        try XCTUnwrap(canvas.layer).render(in: c)
        let bytes = [UInt8](UnsafeBufferPointer(start: try XCTUnwrap(c.data).assumingMemoryBound(to: UInt8.self), count: w * h * 4))
        return ({ x, y in (0..<4).map { Int(bytes[(Int(y) * w + Int(x)) * 4 + $0]) } }, w)
    }

    private func isNear(_ a: [Int], _ b: [Int]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) <= 6 } }

    /// The quarters are where they belong, while the picture moves and once it is still.
    private func check(_ canvas: PictureCanvas, _ place: PictureCanvas.Place, _ moment: String, line: UInt = #line) throws {
        let shown = try pixels(canvas), f = place.frame, h = canvas.bounds.height
        let spots: [(CGFloat, CGFloat, [Int])] = [(0.25, 0.25, [255, 0, 0, 255]), (0.75, 0.25, [0, 255, 0, 255]), (0.25, 0.75, [0, 0, 255, 255]), (0.75, 0.75, [255, 255, 255, 255])]
        for (x, y, color) in spots {
            let point = CGPoint(x: f.minX + f.width * x, y: h - f.maxY + f.height * y)
            guard canvas.bounds.insetBy(dx: 2, dy: 2).contains(point) else { continue }
            XCTAssertTrue(isNear(shown.at(point.x, point.y), color), "\(moment) at \(x), \(y): \(shown.at(point.x, point.y)) and not \(color)", line: line)
        }
        if f.minX > 3 { XCTAssertEqual(shown.at(f.minX - 3, h / 2), [0, 0, 0, 0], "\(moment): nothing beside the picture", line: line) }
    }

    func testThePictureIsInItsPlaceWhileItMovesAndAtRest() throws {
        for info in [CGImageAlphaInfo.premultipliedLast, .noneSkipLast] {
            let canvas = PictureCanvas(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
            let image = try quarters(4_000, 2_000, info: info)
            var place = PictureCanvas.Place(frame: CGRect(x: 10.3, y: 55.2, width: 379.4, height: 189.7), backing: 2)
            canvas.show(image, at: place, keepsLast: false)
            try check(canvas, place, "at once")
            XCTAssertFalse(canvas.isAtRest)
            wait("it is drawn at its best") { canvas.isAtRest }
            try check(canvas, place, "at rest")
            // A small movement brings back the copy that the graphics processor scales.
            place.frame = CGRect(x: 20, y: 60, width: 360, height: 180)
            canvas.move(to: place)
            XCTAssertFalse(canvas.isAtRest)
            wait("the copies are made") { canvas.copyWidth == 2_000 }
            try check(canvas, place, "after a movement")
            // Larger than the view: at once from the whole copy, then from the tiles of the finer one.
            place = PictureCanvas.Place(frame: CGRect(x: -800, y: -350, width: 2_000, height: 1_000), backing: 2, isActualSize: true)
            canvas.move(to: place)
            try check(canvas, place, "at its real size, at once")
            wait("the tiles come") { canvas.copyWidth == 4_000 }
            try check(canvas, place, "at its real size")
            XCTAssertLessThan(canvas.tilePixels, 6_000_000)
            for _ in 0..<12 {
                place.frame.origin.x -= 30
                canvas.move(to: place)
                try check(canvas, place, "moved a little")
            }
            wait("the tiles of the new part come") { canvas.copyWidth == 4_000 }
            try check(canvas, place, "moved")
            XCTAssertLessThan(canvas.tilePixels, 6_000_000, "the tiles out of sight go away")
            // The pixels are already those of the screen: nothing better to draw.
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
            XCTAssertFalse(canvas.isAtRest)
            // Pixels as they are, in a corner of the picture.
            place = PictureCanvas.Place(frame: CGRect(x: -100, y: -3_650, width: 8_000, height: 4_000), backing: 2, showsPixels: true)
            canvas.move(to: place)
            wait("the tiles of the corner come") { canvas.copyWidth == 4_000 }
            try check(canvas, place, "at 400%")
            let corner = try pixels(canvas)
            XCTAssertEqual(corner.at(200, 150), [255, 0, 0, 255])
        }
    }

    /// Larger than its area, the picture ends where the area ends: under it there are its name and the zoom.
    func testALargePictureStaysInItsArea() throws {
        let canvas = PictureCanvas(frame: NSRect(x: 0, y: 34, width: 400, height: 300))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 334), styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(canvas)
        canvas.show(try quarters(1_000, 500), at: PictureCanvas.Place(frame: CGRect(x: -300, y: -200, width: 1_000, height: 500)), keepsLast: false)
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        XCTAssertEqual(canvas.layer?.masksToBounds, true)
        window.close()
    }

    func testAPictureThatReplacesAnotherIsShownWhenItIsReady() throws {
        let canvas = PictureCanvas(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        var place = PictureCanvas.Place(frame: CGRect(x: 10, y: 55, width: 380, height: 190), backing: 2)
        canvas.show(try quarters(1_000, 500), at: place, keepsLast: false)
        XCTAssertEqual(canvas.copyWidth, 1_000)
        // A finer one of the same file: until its copies are ready the first stays.
        canvas.show(try quarters(6_000, 3_000), at: place, keepsLast: true)
        XCTAssertEqual(canvas.copyWidth, 1_000)
        wait("the finer one comes") { canvas.copyWidth == 1_500 }
        try check(canvas, place, "the finer one")
        // Another result at the same place: its tiles take the place of the others all together.
        place = PictureCanvas.Place(frame: CGRect(x: -1_300, y: -600, width: 3_000, height: 1_500), backing: 2, isActualSize: true)
        canvas.move(to: place)
        wait("the tiles come") { canvas.copyWidth == 6_000 }
        let clear = try XCTUnwrap(CGContext(data: nil, width: 6_000, height: 3_000, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        clear.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 0.5))
        clear.fill(CGRect(x: 0, y: 0, width: 6_000, height: 3_000))
        canvas.show(try XCTUnwrap(clear.makeImage()), at: place, keepsLast: true)
        XCTAssertNotEqual(try pixels(canvas).at(390, 290)[3], 128, "the last one stays")
        wait("the other one comes") { (try? self.pixels(canvas).at(390, 290)[3]).map { abs($0 - 128) <= 2 } ?? false }
        // Two copies one over the other would let less through.
        wait("only the tiles are on show") { canvas.copyWidth == 6_000 }
        for x in stride(from: 5, to: 400, by: 13) { XCTAssertEqual(Double(try pixels(canvas).at(CGFloat(x), 150)[3]), 128, accuracy: 2, "at \(x)") }
    }

    /// A zoom from the whole picture to 400% and back, and a movement, on 48 megapixels: each step has
    /// to fit well inside a frame of a 120 Hz screen, which is 8.3 ms.
    func testAStepOfTheZoomTakesAFractionOfAFrame() throws {
        let image = try quarters(8_000, 6_000)
        let area = PictureView.Area(frame: NSRect(x: 0, y: 0, width: 620, height: 460))
        // In a window nobody sees: outside of one nothing would be given to the graphics processor.
        let window = NSWindow(contentRect: area.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.contentView = area
        window.orderFrontRegardless()
        defer { window.close() }
        func show(_ zoom: CGFloat?) { area.show(image, source: nil, pixelSize: CGSize(width: 8_000, height: 6_000), isTransparent: false, zoom: zoom) }
        show(nil)
        wait("the copies are ready") { area.canvas.isAtRest }
        var times: [Double] = []
        for i in 0..<240 {
            let share = 1 - abs(Double(i) / 120 - 1)
            let start = ProcessInfo.processInfo.systemUptime
            show(CGFloat(0.16 * pow(25, share)))
            CATransaction.flush()
            // What the other threads have made in the meantime comes here too.
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.0005))
            CATransaction.flush()
            times.append((ProcessInfo.processInfo.systemUptime - start) * 1_000 - 0.5)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.006))
        }
        let sorted = times.sorted(), mean = times.reduce(0, +) / Double(times.count)
        print(String(format: "zoom step: mean %.2f ms, 95%% below %.2f ms, longest %.2f ms", mean, sorted[227], sorted[239]))
        XCTAssertLessThan(mean, 2)
        XCTAssertLessThan(sorted[227], 8.3)
    }
}
