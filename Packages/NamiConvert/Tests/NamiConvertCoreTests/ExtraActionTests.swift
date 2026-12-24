import XCTest
import CoreImage
@testable import NamiConvertCore

/// A test for each of the actions in ActionsExtra.
final class ExtraActionTests: XCTestCase {
    private let space = CGColorSpace(name: CGColorSpace.sRGB)!

    /// PNG drawn on the fly with a Core Graphics context (origin at the bottom left).
    private func drawn(_ width: Int, _ height: Int, alpha: Bool = false, _ draw: @escaping (CGContext) -> Void) -> (URL) -> URL {
        { dir in
            let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: self.space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            if !alpha { ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: width, height: height)) }
            draw(ctx)
            return Fixture.write([ctx.makeImage()!], to: dir.appendingPathComponent("drawn.png"), type: "public.png")
        }
    }

    private func gray(_ v: CGFloat) -> CGColor { CGColor(srgbRed: v / 255, green: v / 255, blue: v / 255, alpha: 1) }

    /// Two gray halves (100 on the left, 150 on the right): low contrast, useful for the tone adjustments.
    private var flatTwoTone: (URL) -> URL {
        drawn(100, 40) { c in
            c.setFillColor(self.gray(100)); c.fill(CGRect(x: 0, y: 0, width: 50, height: 40))
            c.setFillColor(self.gray(150)); c.fill(CGRect(x: 50, y: 0, width: 50, height: 40))
        }
    }

    private func assertNear(_ a: [Int], _ b: [Int], _ tol: Int, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.count, b.count, file: file, line: line)
        for (x, y) in zip(a, b) { XCTAssertLessThanOrEqual(abs(x - y), tol, "\(a) vs \(b)", file: file, line: line) }
    }

    // MARK: Geometry

    func testAspectPad() async {
        guard let r = await apply(ActionStep(.aspectPad, params: ["ratio": .text("16:9")])) else { return }
        XCTAssertEqual([r.after.width, r.after.height], [213, 120])
        XCTAssertEqual(r.after.at(0, 60), [255, 255, 255, 255])
        XCTAssertEqual(r.after.at(212, 60), [255, 255, 255, 255])
        guard let p = await apply(ActionStep(.aspectPad, params: ["ratio": .text("1:1"), "color": .color(.black)])) else { return }
        XCTAssertEqual([p.after.width, p.after.height], [160, 160])
        XCTAssertEqual(p.after.at(80, 0), [0, 0, 0, 255])
    }

    /// Dark lines tilted by 3 degrees, like a crooked scan.
    private var tiltedLines: (URL) -> URL {
        drawn(400, 300) { c in
            c.translateBy(x: 200, y: 150); c.rotate(by: 3 * .pi / 180); c.translateBy(x: -200, y: -150)
            c.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
            for y in stride(from: 40, to: 260, by: 18) { c.fill(CGRect(x: 60, y: y, width: 280, height: 5)) }
        }
    }

    func testDeskew() async {
        let dir = Fixture.tempDir()
        let url = tiltedLines(dir)
        let kit = ImageToolkit(context: CIContext())
        let angle = Deskew.estimateAngle(kit.pixels(CIImage(contentsOf: url)!), maxAngle: 10)
        XCTAssertEqual(abs(angle), 3, accuracy: 0.4)
        guard let r = await apply(ActionStep(.deskew), source: tiltedLines) else { return }
        XCTAssertTrue(r.after.differs(from: r.before) || r.after.width != r.before.width)
        // After the correction the remaining tilt is almost zero.
        let residual = Deskew.estimateAngle(kit.pixels(CIImage(contentsOf: r.output)!), maxAngle: 10)
        XCTAssertLessThan(abs(residual), 0.6)
    }

    func testBlurredFrame() async {
        guard let r = await apply(ActionStep(.blurredFrame)) else { return }
        XCTAssertEqual([r.after.width, r.after.height], [160, 160])
        XCTAssertEqual(r.after.at(80, 2)[3], 255)
        XCTAssertNotEqual(r.after.at(80, 2), [255, 255, 255, 255], "the background is the blurred image, not a flat color")
    }

    // MARK: Color

    func testDesaturate() async {
        guard let r = await apply(ActionStep(.desaturate)) else { return }
        for (x, y) in [(20, 100), (70, 40), (130, 100), (80, 20)] {
            let p = r.after.at(x, y)
            XCTAssertLessThanOrEqual(max(p[0], p[1], p[2]) - min(p[0], p[1], p[2]), 1, "\(p)")
        }
    }

    func testExtractChannel() async {
        guard let r = await apply(ActionStep(.extractChannel, params: ["channel": .text("green")])) else { return }
        let before = r.before.at(70, 40), after = r.after.at(70, 40)
        assertNear(after, [before[1], before[1], before[1], 255], 2)
    }

    func testRemoveAlpha() async {
        guard let r = await apply(ActionStep(.removeAlpha, params: ["color": .color(.black)]),
                                  source: { Fixture.png(in: $0, border: 10, alpha: true) }) else { return }
        XCTAssertEqual(r.before.at(2, 2)[3], 0)
        XCTAssertEqual(r.after.at(2, 2), [0, 0, 0, 255])
    }

    func testClearTransparent() async {
        let src = drawn(40, 40, alpha: true) { c in
            c.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 0.006)); c.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
            c.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 20, width: 40, height: 20))
        }
        guard let r = await apply(ActionStep(.clearTransparent), source: src) else { return }
        XCTAssertGreaterThan(r.before.at(5, 35)[3], 0)
        XCTAssertEqual(r.after.at(5, 35), [0, 0, 0, 0])
        XCTAssertEqual(r.after.at(5, 5), [0, 0, 255, 255])
    }

    func testMonoMixer() async {
        let red = drawn(20, 20) { c in c.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 20, height: 20)) }
        guard let r = await apply(ActionStep(.monoMixer), source: red) else { return }
        // Pure red with 40% of red: 0.4 × 255 = 102 on every channel.
        assertNear(r.after.at(10, 10), [102, 102, 102, 255], 3)
    }

    // MARK: Adjustments

    func testNormalize() async {
        guard let r = await apply(ActionStep(.normalize), source: flatTwoTone) else { return }
        assertNear(r.after.at(10, 20), [0, 0, 0, 255], 2)
        assertNear(r.after.at(90, 20), [255, 255, 255, 255], 2)
    }

    func testBlackWhitePoints() async {
        guard let r = await apply(ActionStep(.blackWhitePoints, params: ["black": .number(50), "white": .number(200)]), source: flatTwoTone) else { return }
        // (100 - 50) / 150 × 255 = 85; (150 - 50) / 150 × 255 = 170.
        assertNear(r.after.at(10, 20), [85, 85, 85, 255], 3)
        assertNear(r.after.at(90, 20), [170, 170, 170, 255], 3)
    }

    func testAutoWhiteBalance() async {
        let warm = drawn(60, 40) { c in
            c.setFillColor(CGColor(srgbRed: 180 / 255, green: 120 / 255, blue: 100 / 255, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 60, height: 40))
        }
        guard let r = await apply(ActionStep(.autoWhiteBalance), source: warm) else { return }
        let p = r.after.at(30, 20)
        XCTAssertLessThanOrEqual(max(p[0], p[1], p[2]) - min(p[0], p[1], p[2]), 4, "color cast left: \(p)")
        guard let half = await apply(ActionStep(.autoWhiteBalance, params: ["strength": .number(50)]), source: warm) else { return }
        let h = half.after.at(30, 20)
        XCTAssertGreaterThan(h[0] - h[2], 10, "at half strength part of the color cast stays")
    }

    // MARK: Filters

    private func checkChanged(_ step: ActionStep, file: StaticString = #filePath, line: UInt = #line) async {
        guard let r = await apply(step, file: file, line: line) else { return }
        XCTAssertTrue(r.after.differs(from: r.before), "\(step.kind) did not change the image", file: file, line: line)
        XCTAssertEqual([r.after.width, r.after.height], [160, 120], file: file, line: line)
        XCTAssertEqual(r.after.at(0, 0)[3], 255, file: file, line: line)
    }

    func testSoften() async { await checkChanged(ActionStep(.soften, params: ["amount": .number(100)])) }
    func testEnhanceDetails() async { await checkChanged(ActionStep(.enhanceDetails, params: ["amount": .number(100)])) }

    // MARK: Overlays

    func testQRCode() async {
        guard let r = await apply(ActionStep(.qrCode, params: ["text": .text("{name}"), "percent": .number(50), "margin": .number(4)])) else { return }
        XCTAssertTrue(r.after.differs(from: r.before))
        // The code is at the bottom right: black and white modules appear there.
        var dark = 0, light = 0
        for y in 70..<116 { for x in 110..<156 { let p = r.after.at(x, y); if p[0] < 40 { dark += 1 } else if p[0] > 215 && p[2] > 215 { light += 1 } } }
        XCTAssertGreaterThan(dark, 200); XCTAssertGreaterThan(light, 200)
        // Without GPS the default text stays empty: the image does not change.
        guard let none = await apply(ActionStep(.qrCode)) else { return }
        XCTAssertFalse(none.after.differs(from: none.before, by: 0))
    }
}
