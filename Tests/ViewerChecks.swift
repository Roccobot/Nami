// Checks of the parts of the large view that need no window: aspect ratio, bytes, whole numbers
// from damaged files, movement of trackpad and mouse, room of the information panel, contrast and choice of
// the checkerboard tiles. Compiled by run_viewer_checks.py with the app's own source files.

import Cocoa

var failures = 0
func check(_ condition: Bool, _ what: String) {
    if !condition { failures += 1 }
    print((condition ? "  ok    " : "  WRONG ") + what)
}
func same<T: Equatable>(_ got: T, _ expected: T, _ what: String) {
    check(got == expected, "\(what): \(got)" + (got == expected ? "" : ", expected \(expected)"))
}

let italian = Locale(identifier: "it_IT"), american = Locale(identifier: "en_US")

print("Aspect ratio")
let ratios: [(Double, Double, String)] = [
    (6000, 4000, "3:2"), (4000, 6000, "2:3"), (1920, 1080, "16:9"), (1080, 1920, "9:16"), (4032, 3024, "4:3"),
    (1366, 768, "16:9"), (6000, 4002, "3:2"), (6048, 4024, "3:2"), (4288, 2848, "3:2"), (4080, 3072, "4:3"),
    (1000, 667, "3:2"), (800, 533, "3:2"), (848, 480, "16:9"), (1920, 1088, "16:9"), (1000, 1000, "1:1"),
    (1920, 1200, "8:5"), (1080, 2400, "9:20"), (1170, 2532, "6:13"), (5120, 1440, "32:9"), (17, 16, "17:16"),
    (2480, 3508, "1:1,41"), (3508, 2480, "1,41:1"), (1998, 1080, "1,85:1"), (4096, 2160, "1,90:1"), (3440, 1440, "2,39:1"),
    (1, 500, "1:500"), (24.5, 24.5, "1:1"), (0, 10, ""), (.infinity, 10, ""), (.nan, 10, ""),
]
for (w, h, text) in ratios { same(ImageFacts.ratioText(width: w, height: h, locale: italian), text, "\(w) x \(h)") }
same(ImageFacts.ratioText(width: 1998, height: 1080, locale: american), "1.85:1", "1998 x 1080, US region")
for (w, h, text) in [(1920, 1080, "16:9"), (1080, 1920, "9:16"), (6000, 4000, "3:2"), (6016, 4016, "3:2"), (1000, 1000, "1:1"), (1700, 1100, nil), (1300, 1000, nil), (5000, 700, nil)] as [(Double, Double, String?)] {
    check(ImageFacts.familiarRatioText(width: w, height: h) == text, "\(Int(w)) x \(Int(h)): \(text ?? "no name")")
}
let sorted = ImageFacts.familiarRatios.map { Double($0.0) / Double($0.1) }.sorted()
let gap = zip(sorted, sorted.dropFirst()).map { ($1 - $0) / $1 }.min()!
check(gap > 2 * ImageFacts.ratioTolerance, String(format: "closest familiar ratios %.2f%% apart, tolerance %.2f%%", gap * 100, ImageFacts.ratioTolerance * 100))

print("Bytes")
same(ImageFacts.bytesText(8_412_345, locale: italian), "8.412.345 bytes", "Italian region")
same(ImageFacts.bytesText(8_412_345, locale: american), "8,412,345 bytes", "US region")
same(ImageFacts.bytesText(1234, locale: italian), "1.234 bytes", "four digits")
same(ImageFacts.bytesText(1, locale: italian), "1 byte", "one byte")

print("Values from damaged files")
check(ImageFacts.whole(.infinity) == nil && ImageFacts.whole(.nan) == nil && ImageFacts.whole(1e30) == nil, "infinity, not a number and 1e30 give nothing")
check(ImageFacts.altitude(.infinity) == nil && ImageFacts.altitude(4_294_967_295) == nil, "absurd altitudes give nothing")
check(ImageFacts.altitude(-86.4) == -86, "altitude below sea level: -86")
check(ImageFacts.place(latitude: 0, longitude: 0) == nil && ImageFacts.place(latitude: .nan, longitude: 12) == nil && ImageFacts.place(latitude: 91, longitude: 12) == nil && ImageFacts.place(latitude: 44, longitude: -181) == nil,
      "two zeros, not a number and a place out of the Earth are no place")
check(ImageFacts.place(latitude: 0, longitude: 32.5)?.longitude == 32.5 && ImageFacts.place(latitude: -90, longitude: 180)?.latitude == -90, "the equator, the pole and the date line are places")
let filmed: [(String, Double, Double, Double?)] = [
    ("+44.0600+012.5700+010.000/", 44.06, 12.57, 10), ("+44.0600+012.5700/", 44.06, 12.57, nil), ("-33.8568-070.6500", -33.8568, -70.65, nil),
    ("+27.5916+086.5640+8850CRSWGS_84/", 27.5916, 86.564, 8850), ("+00.0000-078.4500-003.5/", 0, -78.45, -3.5),
]
check(filmed.allSatisfy { text, latitude, longitude, altitude in
    ImageFacts.place(iso6709: text).map { $0.latitude == latitude && $0.longitude == longitude && $0.altitude == altitude } ?? false
}, "the place of a video, with and without its altitude")
let unplaced = ["", "/", "+00.0000+000.0000/", "44.06, 12.57", "+4403.6+01234.2/", "+44.0600/", "Rimini", "+99.0000+012.5700/"]
check(unplaced.allSatisfy { ImageFacts.place(iso6709: $0) == nil }, "a text that is no place gives nothing: \(unplaced.filter { ImageFacts.place(iso6709: $0) != nil })")
check(ImageFacts.pixels(width: 1e19, height: 10) == nil && ImageFacts.pixels(width: 100, height: 0) == nil, "absurd or empty sizes give nothing")
let silent = ["", "    ", "\0\0\0", " \n\t", "----", "- - -", "...", "?", "unknown", " Unknown ", "N/A", "und", "None", "0/0"]
check(silent.allSatisfy { ImageFacts.saying($0) == nil }, "a field that says nothing gives nothing: \(silent.filter { ImageFacts.saying($0) != nil })")
same(ImageFacts.saying("X-T5      ") ?? "nothing", "X-T5", "a name without the spaces after it")
same(ImageFacts.saying("Camera\0\0") ?? "nothing", "Camera", "a name without the zeros after it")
let telling = ["0", "f/2.8", "Off", "写真", "Unknown Mortal Orchestra", "J. J.", "RGB 24 bit\n8 bit/channel", "1/250 s"]
check(telling.allSatisfy { ImageFacts.saying($0) == $0 }, "a field with something in it stays as it is: \(telling.filter { ImageFacts.saying($0) != $0 })")

print("Trackpad")
let view = CGSize(width: 1000, height: 700)
func pan(_ origin: CGPoint, _ size: CGSize, _ dx: CGFloat, _ dy: CGFloat) -> CGPoint {
    LargeImagePan.origin(from: origin, size: size, view: view, delta: CGVector(dx: dx, dy: dy))
}
let big = CGSize(width: 3000, height: 2000)
same(pan(CGPoint(x: -1000, y: -600), big, 30, -20), CGPoint(x: -970, y: -620), "larger image moves both ways")
same(pan(CGPoint(x: -1000, y: -600), big, 5000, 5000), CGPoint(x: 0, y: 0), "stops at the left and bottom edges")
same(pan(CGPoint(x: -1000, y: -600), big, -5000, -5000), CGPoint(x: -2000, y: -1300), "stops at the right and top edges")
same(pan(CGPoint(x: -500, y: 100), CGSize(width: 2000, height: 500), 40, 40), CGPoint(x: -460, y: 100), "the axis that fits stays still")
same(pan(CGPoint(x: 300, y: -600), big, 10, 0), CGPoint(x: 300, y: -600), "dragged past the edge: no jump outwards")
same(pan(CGPoint(x: 300, y: -600), big, -10, 0), CGPoint(x: 290, y: -600), "dragged past the edge: comes back without a jump")
check(!LargeImagePan.overflows(image: CGSize(width: 1000.4, height: 700), view: view), "a rounded fit is not a zoomed image")
check(!LargeImagePan.isTouch(precise: false, phase: [], momentum: []), "a wheel is not a trackpad")
check(!LargeImagePan.isTouch(precise: true, phase: [], momentum: []), "a wheel with precise deltas is not a trackpad")
check(LargeImagePan.isTouch(precise: true, phase: .changed, momentum: []) && LargeImagePan.isTouch(precise: true, phase: [], momentum: .changed), "fingers and momentum are")

func run(_ moves: [(CGFloat, CGFloat, NSEvent.Phase, NSEvent.Phase)], canPan: Bool, canSwitch: Bool) -> [TrackpadScroll.Step] {
    var scroll = TrackpadScroll()
    return moves.map { scroll.step(deltaX: $0.0, deltaY: $0.1, phase: $0.2, momentum: $0.3, canPan: canPan, canSwitch: canSwitch) }.filter { $0 != .none }
}
let stroke: [(CGFloat, CGFloat, NSEvent.Phase, NSEvent.Phase)] =
    [(5, 0, .began, [])] + Array(repeating: (20, 1, .changed, []), count: 10) + [(0, 0, .ended, [])] + Array(repeating: (30, 0, [], .changed), count: 20)
same(run(stroke, canPan: false, canSwitch: false).count, 0, "option off, whole image in view: images changed")
same(run(stroke, canPan: false, canSwitch: true), [.showLeft], "option on: one image per stroke, momentum included")
same(run(stroke.map { (-$0.0, $0.1, $0.2, $0.3) }, canPan: false, canSwitch: true), [.showRight], "option on, the other way")
same(run(stroke.map { ($0.1, $0.0, $0.2, $0.3) }, canPan: false, canSwitch: true).count, 0, "option on, vertical stroke: images changed")
check(run(stroke, canPan: true, canSwitch: false).allSatisfy { if case .pan = $0 { return true } else { return false } }, "larger image: only movement, momentum included")
var zooming = TrackpadScroll()
_ = zooming.step(deltaX: 0, deltaY: 5, phase: .began, momentum: [], canPan: true, canSwitch: false)
zooming.spend()
check(zooming.step(deltaX: 0, deltaY: 9, phase: [], momentum: .changed, canPan: true, canSwitch: false) == .none, "momentum of a zoom does not move the image")
check(zooming.step(deltaX: 0, deltaY: 9, phase: .began, momentum: [], canPan: true, canSwitch: false) != .none, "the next gesture moves it")

print("Which device scrolls")
var fingers = TrackpadTouches()
check(!fingers.areThere(at: 10), "no news of fingers: none")
fingers.read(count: 2, at: 10)
check(fingers.areThere(at: 10.5) && !fingers.areThere(at: 11.5), "two fingers are there, until the news is a second old")
fingers.read(count: 0, at: 10.6)
check(!fingers.areThere(at: 10.7), "lifted fingers are not")
func devices(_ events: [(NSEvent.Phase, NSEvent.Phase, Bool)]) -> [ScrollDevice] {
    var reader = ScrollDeviceReader()
    return events.map { reader.device(isTouch: LargeImagePan.isTouch(precise: true, phase: $0.0, momentum: $0.1), phase: $0.0, momentum: $0.1, hasFingers: $0.2) }
}
same(devices([(.mayBegin, [], true), (.began, [], true), (.changed, [], true), (.ended, [], false), ([], .began, false), ([], .changed, false)]),
     Array(repeating: .trackpad, count: 6), "scroll with touches, momentum included")
same(devices([(.began, [], false), (.changed, [], false), (.ended, [], false), ([], .began, false), ([], .changed, false)]),
     Array(repeating: .magicMouse, count: 5), "scroll with no touches, momentum included")
same(devices([(.began, [], false), (.changed, [], true), (.ended, [], false)]), [.magicMouse, .trackpad, .trackpad], "touches that arrive after the first event")
same(devices([([], [], false), ([], [], true)]), [.wheel, .wheel], "precise deltas with no phase")

print("Clicks of a wheel")
var wheel = WheelClicks()
same([1, 2, 4, 1].map { wheel.count(deltaY: 0.1 * $0, raw: $0, isPrecise: false, at: 1) }, [1, 2, 4, 1], "one step for each click, however fast macOS says it goes")
same(wheel.count(deltaY: -7, raw: -1, isPrecise: false, at: 1), -1, "one click down, accelerated")
var heavy = WheelClicks()
same([3, 3, 6].map { heavy.count(deltaY: $0, raw: Double($0), isPrecise: false, at: 1) }, [1, 1, 2], "a mouse that counts three for each click")
var unknown = WheelClicks()
same([12, -5, 0].map { unknown.count(deltaY: $0, raw: 0, isPrecise: false, at: 1) }, [1, -1, 0], "no raw movement: one step for each event")
var smooth = WheelClicks()
let slide = (0..<20).map { smooth.count(deltaY: 6, raw: 0, isPrecise: true, at: 5 + Double($0) / 60) }
same(slide.first, 1, "smooth driver: the first event is a step")
same(slide.reduce(0, +), 3, "smooth driver: 120 points are three steps")
same(smooth.count(deltaY: -2, raw: 0, isPrecise: true, at: 5.4), -1, "smooth driver: turned back, a step at once")

print("Steps of the zoom")
let range: ClosedRange<CGFloat> = 0.05...10
func steps(_ ratio: CGFloat, _ clicks: [Int]) -> [Int] {
    var now = ratio
    return clicks.map { now = ZoomSteps.ratio(after: $0, from: now, in: range); return Int((now * 100).rounded()) }
}
same(steps(0.74, [1, 1, 1, 1, 1]), [80, 90, 100, 110, 125], "from 74%, up")
same(steps(1.5, [-1, -1, -1, -1]), [140, 125, 110, 100], "from 150%, down")
same(steps(0.985, [1]), [100], "from 98.5%, up: 100% is never jumped over")
same(steps(0.9, [3]), [100], "three clicks at once stop at 100%")
same(steps(1, [3]), [140], "three clicks at once from 100%")
same(steps(9.9, [1, 1]), [1000, 1000], "stops at the largest zoom")
same(steps(0.05, [-1]), [5], "stops at the smallest zoom")
same(ZoomSteps.ratio(after: 1, from: 14, in: range), 14, "already beyond the largest zoom: no jump back")

print("Pauses of the zoom")
same(ZoomRests(fit: 0.4).ratios, [0.4, 1], "the fitted size and 100%")
same(ZoomRests(fit: 3, actualSize: false).ratios, [3], "100% off")
same(ZoomRests(fit: nil, actualSize: false).ratios, [], "both off")
same(ZoomRests(fit: 0.98).ratios, [1], "a fitted size next to 100%: one pause, not two")
same(ZoomRests(fit: 0.98, actualSize: false).ratios, [0.98], "the same with 100% off")
same(ZoomRests(fit: .infinity).ratios, [1], "a size that is not a number is no rest")
let fitted = ZoomRests(fit: 0.57), none = ZoomRests(actualSize: false)
same(ZoomSteps.ratio(after: 1, from: 0.55, in: range, rests: fitted), 0.57, "a click of the wheel stops at the fitted size")
same(ZoomSteps.ratio(after: 1, from: 0.57, in: range, rests: fitted), 0.6, "and the next one goes on")
same(ZoomSteps.ratio(after: -5, from: 0.9, in: range, rests: fitted), 0.57, "five clicks down at once stop there")
same(ZoomSteps.ratio(after: 3, from: 0.9, in: range, rests: none), 1.25, "no pauses: three clicks at once go past 100%")
/// How far a finger goes in points while the zoom holds at each rest, from a size to another.
func pauses(from start: CGFloat, to end: CGFloat, rests: ZoomRests, _ zoom: GlideZoom = .stroke) -> [Int: Int] {
    var zoom = zoom, now = start, held: [Int: Int] = [:]
    let step: CGFloat = end > start ? 1 : -1
    for _ in 0..<20000 where step > 0 ? now < end : now > end {
        now = zoom.move(by: step, from: now, in: range, rests: rests)
        if rests.index(at: now) != nil { held[Int((now * 100).rounded()), default: 0] += 1 }
    }
    return held
}
func isAbout(_ held: [Int: Int], _ expected: [Int: Int]) -> Bool {
    held.keys.sorted() == expected.keys.sorted() && held.allSatisfy { abs($0.value - expected[$0.key]!) <= 2 }
}
let longHold = Int(2 * GlideZoom.strokeHold / GlideZoom.sensitivity)
var held2 = pauses(from: 0.3, to: 2, rests: fitted)
check(isAbout(held2, [57: longHold, 100: longHold]), "a finger up holds at the fitted size and at 100%: \(held2)")
held2 = pauses(from: 2, to: 0.3, rests: fitted)
check(isAbout(held2, [57: longHold, 100: longHold]), "and a finger down: \(held2)")
held2 = pauses(from: 0.3, to: 2, rests: none)
check(held2.isEmpty, "no pauses: \(held2)")
held2 = pauses(from: 0.57, to: 2, rests: fitted)
check(isAbout(held2, [100: longHold]), "from the fitted size it starts at once: \(held2)")
held2 = pauses(from: 1, to: 2, rests: fitted)
check(isAbout(held2, [100: longHold / 2]), "a finger that starts at 100% stays there for a while: \(held2)")
held2 = pauses(from: 1, to: 2, rests: fitted, .pinch)
check(held2.isEmpty, "a pinch leaves it at once: \(held2)")
let pinched = Int(2 * GlideZoom.pinchHold / GlideZoom.sensitivity)
held2 = pauses(from: 0.3, to: 2, rests: fitted, .pinch)
check(isAbout(held2, [57: pinched, 100: pinched]), "and pauses for less: \(held2)")
var again = GlideZoom.stroke
var place: CGFloat = 0.5
for _ in 0..<400 where place < 0.57 { place = again.move(by: 1, from: place, in: range, rests: fitted) }
same(again.move(by: 1, from: place, in: range, rests: fitted), 0.57, "the same gesture holds at the fitted size")
again.begin()
check(again.move(by: 1, from: 0.57, in: range, rests: fitted) > 0.57, "a new one leaves it at once")
again.begin()
check(again.move(by: -1, from: 0.57, in: range, rests: fitted) < 0.57, "the other way too")
var jump = GlideZoom.stroke
same(jump.move(by: 1000, from: 0.3, in: range, rests: fitted), 0.57, "one long movement stops at the first rest")
var narrower = GlideZoom.stroke
_ = narrower.move(by: 1, from: 0.4, in: range, rests: fitted)
check(abs(narrower.move(by: 10, from: 0.4007, in: range, rests: ZoomRests(fit: 0.3)) / 0.4007 - exp(0.018)) < 1e-9, "the window changes size during a gesture: no jump")

print("Zoom that follows a finger")
var glide = GlideZoom.stroke
let start: CGFloat = 0.74
var now = start
now = glide.move(by: 10, from: now, in: range)
check(abs(now / start - exp(0.018)) < 1e-9, "no jump at the first movement: \(now)")
for _ in 0..<200 where now < 1 { now = glide.move(by: 10, from: now, in: range) }
same(now, 1, "it stops at exactly 100%")
var held = 0
while now == 1, held < 100 { now = glide.move(by: 10, from: now, in: range); held += 1 }
check((14...20).contains(held), "about 180 points of the stroke go by at 100%: \(held * 10)")
for _ in 0..<1000 { now = glide.move(by: 30, from: now, in: range) }
check(abs(now - 10) < 1e-9, "stops at the largest zoom: \(now)")
now = glide.move(by: -10, from: now, in: range)
check(now < 10, "and comes back at once")
var there = GlideZoom.stroke
var back: CGFloat = 2
for points in [40, 70, -30, -80] as [CGFloat] { back = there.move(by: points, from: back, in: range) }
check(abs(back - 2) < 1e-9, "the same stroke back gives the same zoom: \(back)")
now = glide.move(by: 10, from: 0.5, in: range)
check(abs(now / 0.5 - exp(0.018)) < 1e-9, "a zoom changed elsewhere is the new start: \(now)")

print("Finger on a Magic Mouse")
typealias Move = (CGFloat, CGFloat, NSEvent.Phase, NSEvent.Phase)
func finger(_ moves: [Move], _ use: MagicMouseUse, canPan: Bool = false) -> [ScrollPlan] {
    var scroll = MagicMouseScroll()
    return moves.map { scroll.step(deltaX: $0.0, deltaY: $0.1, phase: $0.2, momentum: $0.3, use: use, canPan: canPan) }.filter { $0 != .none }
}
let across: [Move] = [(2, 0, .began, [])] + Array(repeating: (12, 1, .changed, []), count: 10) + [(0, 0, .ended, [])] + Array(repeating: (20, 1, [], .changed), count: 10)
let upwards: [Move] = across.map { ($0.1, $0.0, $0.2, $0.3) }
func zoom(_ plans: [ScrollPlan]) -> CGFloat? {
    plans.reduce(0) { sum, plan in if case .glide(let points) = plan, let sum { return sum + points } else { return nil } }
}
same(zoom(finger(upwards, .zoom)), 322, "options off: every point up zooms, momentum included")
same(zoom(finger(upwards, .sideways)), 322, "left and right change image: up and down zoom just the same")
same(finger(across, .sideways), [.showLeft], "one image for each stroke, and no zoom")
same(finger(across.map { (-$0.0, $0.1, $0.2, $0.3) }, .sideways), [.showRight], "the other way")
same(finger(upwards, .upAndDown), [.showPrevious], "up and down change image: one for each stroke, and no zoom")
same(finger(upwards.map { ($0.0, -$0.1, $0.2, $0.3) }, .upAndDown), [.showNext], "the other way")
same(finger(across, .upAndDown).count, 0, "up and down change image, sideways stroke: nothing")
check(finger(upwards, .upAndDown, canPan: true).allSatisfy { if case .pan(let delta) = $0 { return delta.dy <= 0 } else { return false } }, "larger image: it moves")
var command = MagicMouseScroll()
_ = command.step(deltaX: 0, deltaY: 5, phase: .began, momentum: [], use: .upAndDown, canPan: true)
command.spend()
check(command.step(deltaX: 0, deltaY: 9, phase: [], momentum: .changed, use: .upAndDown, canPan: true) == .none, "momentum of a zoom does not move the image")

print("Wheel that changes image")
func turn(_ dx: CGFloat, _ dy: CGFloat, _ image: CGSize, isPrecise: Bool = false) -> CGVector? {
    LargeImagePan.wheelDelta(deltaX: dx, deltaY: dy, isPrecise: isPrecise, image: image, view: view)
}
same(turn(0, -3, big), CGVector(dx: 0, dy: 30), "larger image: three lines down move it by 30 points")
same(turn(0, -3, big, isPrecise: true), CGVector(dx: 0, dy: 3), "smooth driver: the points it gives")
same(turn(2, 0, big), CGVector(dx: 20, dy: 0), "a wheel turned sideways moves it sideways")
check(turn(0, -3, CGSize(width: 900, height: 700)) == nil, "image in view: it changes image")
same(turn(0, -3, CGSize(width: 3000, height: 500)), CGVector(dx: -30, dy: 0), "only wider: up and down go through its width")
same(turn(3, 0, CGSize(width: 800, height: 2000)), CGVector(dx: 0, dy: -30), "only taller: sideways goes through its height")

print("Place of a zoomed image")
func grow(_ old: CGRect, _ factor: CGFloat, around point: CGPoint) -> CGPoint {
    LargeImagePan.origin(zooming: old, to: CGSize(width: old.width * factor, height: old.height * factor), around: point, view: view)
}
same(grow(CGRect(x: 300, y: 250, width: 400, height: 200), 2, around: CGPoint(x: 310, y: 260)), CGPoint(x: 100, y: 150), "still in view: it stays in the middle")
same(grow(CGRect(x: -1000, y: -600, width: 3000, height: 2000), 1.5, around: CGPoint(x: 200, y: 400)), CGPoint(x: -1600, y: -1100), "larger: the point under the pointer stays still")
same(grow(CGRect(x: 0, y: -600, width: 3000, height: 2000), 0.5, around: CGPoint(x: 1000, y: 0)), CGPoint(x: 0, y: -300), "larger, smaller again: no gap at the edges")
same(grow(CGRect(x: 600, y: 500, width: 400, height: 200), 2, around: CGPoint(x: 600, y: 500)), CGPoint(x: 600, y: 500), "dragged elsewhere: it stays there")

print("Two fingers before any choice")
check(TrackpadDefault.threeFingersReachApps(settings: [1, 1]) && TrackpadDefault.threeFingersReachApps(settings: [1, nil]), "'Swipe between pages' with three fingers: they reach the apps")
check(!TrackpadDefault.threeFingersReachApps(settings: [2, 2]) && !TrackpadDefault.threeFingersReachApps(settings: [0, nil]), "three fingers change Space, or do nothing: they don't")
check(!TrackpadDefault.threeFingersReachApps(settings: [nil, nil]) && !TrackpadDefault.threeFingersReachApps(settings: [1, 2]), "no setting, or one trackpad of two: they don't")
check(TrackpadDefault.twoFingersChangeImage(chosen: nil, threeFingersReachApps: false), "no choice, three fingers kept by macOS: two fingers change image")
check(!TrackpadDefault.twoFingersChangeImage(chosen: nil, threeFingersReachApps: true), "no choice, three fingers reach the apps: as before, off")
check(!TrackpadDefault.twoFingersChangeImage(chosen: false, threeFingersReachApps: false) && TrackpadDefault.twoFingersChangeImage(chosen: true, threeFingersReachApps: true), "a choice stays as it was made")

print("Room of the information panel")
let card = CGSize(width: 320, height: 400)
check(ScandaglioRoom.fits(least: card, in: CGSize(width: 350, height: 430)), "350 x 430 is enough for 320 x 400")
check(!ScandaglioRoom.fits(least: card, in: CGSize(width: 349, height: 900)), "one point narrower is not")
check(!ScandaglioRoom.fits(least: card, in: CGSize(width: 900, height: 429)), "one point lower is not")

print("Contrast of a drawing on the tiles (the closer tile counts)")
func line(_ name: String, _ level: Double) {
    let l = Contrast.luminance(gray: level)
    let today = (Contrast.ratio(l, Contrast.luminance(gray: 0x40)), Contrast.ratio(l, Contrast.luminance(gray: 0xDD)))
    print(String(format: "  %@  light tiles %5.2f  dark tiles %5.2f  plain dark theme #404040 %5.2f  plain light theme #DDDDDD %5.2f",
                 name, Contrast.least(l, on: .light), Contrast.least(l, on: .dark), today.0, today.1))
}
line("black #000000", 0); line("gray  #808080", 0x80); line("white #FFFFFF", 0xFF)
let worst = (0...255).map { level -> (Int, Double) in
    let l = Contrast.luminance(gray: Double(level))
    return (level, max(Contrast.least(l, on: .light), Contrast.least(l, on: .dark)))
}.min { $0.1 < $1.1 }!
check(worst.1 >= 3, String(format: "worst gray with the tiles chosen by drawing: #%02X, %.2f:1", worst.0, worst.1))

print("Lines along the edges of an image")
let room = CGRect(x: 0, y: 0, width: 1200, height: 800)
/// The ends of the lines, two by two.
func ends(_ image: CGRect) -> [[CGPoint]] {
    var lines: [[CGPoint]] = []
    EdgeLinesView.path(around: image, in: room)?.applyWithBlock { element in
        let point = element.pointee.points[0]
        if element.pointee.type == .moveToPoint { lines.append([point]) } else { lines[lines.count - 1].append(point) }
    }
    return lines
}
let four = ends(CGRect(x: 300, y: 200, width: 600, height: 400))
same(four.count, 4, "an image in view: four lines")
same(Set(four.filter { $0[0].x == $0[1].x }.map { $0[0].x }), [299.5, 900.5], "the upright ones are half a point outside it")
same(Set(four.filter { $0[0].y == $0[1].y }.map { $0[0].y }), [199.5, 600.5], "and so are the level ones")
check(four.allSatisfy { line in
    line[0].x == line[1].x ? Set(line.map(\.y)) == [0, 800] : Set(line.map(\.x)) == [0, 1200]
}, "each line goes from one side of the view to the other")
same(ends(CGRect(x: 500, y: -5000, width: 9000, height: 12_000)).map { $0[0].x }, [499.5], "one edge in view: one line, where the image has it")
check(EdgeLinesView.path(around: CGRect(x: -40_000, y: -30_000, width: 90_000, height: 60_000), in: room) == nil, "every edge out of the view: no line")

print("Transparent pixels, one by one")
func picture(_ width: Int, _ height: Int, alpha: CGImageAlphaInfo = .premultipliedLast, holes: [CGRect] = [], opacity: CGFloat = 0) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alpha.rawValue)!
    context.setFillColor(CGColor(srgbRed: 0.2, green: 0.4, blue: 0.8, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    for hole in holes {
        context.clear(hole)
        context.setFillColor(CGColor(srgbRed: 0.2, green: 0.4, blue: 0.8, alpha: opacity))
        context.fill(hole)
    }
    return context.makeImage()!
}
let hole = picture(2400, 1600, holes: [CGRect(x: 1201, y: 803, width: 2, height: 2)])
check(TransparencyFacts.hasTransparentPixel(hole), "a hole of two pixels in a large picture is found")
check(!TransparencyFacts.read(NSImage(cgImage: hole, size: .zero)).isTransparent, "the sample alone misses it")
check(TransparencyFacts.hasTransparentPixel(picture(300, 200, holes: [CGRect(x: 0, y: 0, width: 1, height: 1)], opacity: 0.9)), "one pixel at 90% is found")
check(!TransparencyFacts.hasTransparentPixel(picture(300, 200)), "an alpha channel with nothing transparent is opaque")
check(!TransparencyFacts.hasTransparentPixel(picture(300, 200, alpha: .noneSkipLast)), "a picture without alpha channel is opaque")
let started = Date()
let isLargeTransparent = TransparencyFacts.hasTransparentPixel(picture(9000, 6000))
check(!isLargeTransparent, String(format: "a picture of 54 megapixels is read whole, in %.2f s with the drawing of it", -started.timeIntervalSinceNow))

print("Text on the information panel, white image behind, glass counted as clear")
let tint = 0.62, ground = 255 * (1 - tint)
let groundLight = Contrast.luminance(gray: ground)
let values = Contrast.ratio(1, groundLight), labels = Contrast.ratio(Contrast.luminance(gray: 255 * 0.8 + ground * 0.2), groundLight)
let oldGround = 255 * 0.45
let oldLabels = Contrast.ratio(Contrast.luminance(gray: 255 * 0.65 + oldGround * 0.35), Contrast.luminance(gray: oldGround))
check(values >= 4.5 && labels >= 4.5, String(format: "values %.2f:1, labels %.2f:1 (labels before: %.2f:1)", values, labels, oldLabels))

print("Tiles read from real images")
func bitmap(alpha: Bool, _ draw: (NSRect) -> Void) -> NSImage {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 200, pixelsHigh: 200, bitsPerSample: 8, samplesPerPixel: alpha ? 4 : 3,
                               hasAlpha: alpha, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: alpha ? 32 : 0)!
    let image = NSImage(size: NSSize(width: 200, height: 200))
    if alpha, let context = NSGraphicsContext(bitmapImageRep: rep) {
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = context
        draw(NSRect(x: 0, y: 0, width: 200, height: 200))
        NSGraphicsContext.restoreGraphicsState()
    }
    image.addRepresentation(rep)
    return image
}
func disc(_ color: NSColor) -> NSImage { bitmap(alpha: true) { color.setFill(); NSBezierPath(ovalIn: $0.insetBy(dx: 30, dy: 30)).fill() } }
/// The tiles in the light theme and in the dark one.
func facts(_ image: NSImage) -> String {
    let f = TransparencyFacts.read(image)
    return f.isTransparent ? "\(f.tiles(isDark: false)), \(f.tiles(isDark: true))" : "none"
}
func gray(_ level: CGFloat) -> NSColor { NSColor(srgbRed: level, green: level, blue: level, alpha: 1) }
same(facts(disc(.black)), "light, light", "black drawing: light tiles in both themes")
same(facts(disc(gray(0.3))), "light, light", "dark gray drawing: light tiles in both themes")
same(facts(disc(.white)), "dark, dark", "white drawing: dark tiles in both themes")
same(facts(disc(gray(0.5))), "light, dark", "gray drawing: the tiles of the theme")
same(facts(disc(NSColor(srgbRed: 0.1, green: 0.5, blue: 0.5, alpha: 1))), "light, dark", "teal drawing: the tiles of the theme")
same(facts(bitmap(alpha: true) { NSColor.blue.setFill(); $0.fill() }), "none", "alpha channel, no transparent pixel")
same(facts(bitmap(alpha: false) { _ in }), "none", "no alpha channel")
let halves = bitmap(alpha: true) {
    let (left, right) = $0.insetBy(dx: 30, dy: 30).divided(atDistance: 70, from: .minXEdge)
    NSColor.black.setFill(); left.fill()
    NSColor.white.setFill(); right.fill()
}
same(facts(halves), "light, dark", "half black, half white: no tiles serve both, so those of the theme")

print("How strong the board is")
func look(_ color: NSColor, _ surface: TransparencySurface) -> String {
    let look = TransparencyFacts.read(disc(color)).look(on: surface)
    return "\(look.tiles) \(look.opacity)"
}
let lightGlass = TransparencySurface.glass(isDark: false, opacity: 0.5), darkGlass = TransparencySurface.glass(isDark: true, opacity: 0.5)
same(look(gray(0.4), lightGlass), "light 0.5", "a drawing that shows on the tiles of the theme: as faint as the surface wants, light theme")
same(look(gray(0.6), darkGlass), "dark 0.5", "the same in the dark theme")
for opacity in [0.5, 0.6, 0.75] {
    same(look(.white, .glass(isDark: false, opacity: opacity)), "dark \(opacity)", "a white drawing in the light theme: the opposite tiles, as faint as in the dark one, at \(opacity)")
    same(look(.black, .glass(isDark: true, opacity: opacity)), "light \(opacity)", "a black drawing in the dark theme: the opposite tiles, as faint as in the light one, at \(opacity)")
}
/// The board is stronger than `surface` wants, and not as strong as it can be.
func isRaised(_ color: NSColor, _ surface: TransparencySurface, _ tiles: CheckerTiles) -> Bool {
    let look = TransparencyFacts.read(disc(color)).look(on: surface)
    return look.tiles == tiles && look.opacity > surface.opacity && look.opacity < TransparencyFacts.strongOpacity
}
same(isRaised(gray(0.37), darkGlass, .light), true, "a dark gray drawing in the dark theme: the opposite tiles, only as strong as it takes")
same(isRaised(gray(0.4), TransparencySurface(isDark: false, level: 0, opacity: 0.5), .light), true, "a dark drawing over black in the light theme: its tiles, only as strong as it takes")
same(isRaised(NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.25), lightGlass, .dark), true, "a faint white drawing in the light theme: the board that shows through it counts")

for path in CommandLine.arguments.dropFirst() {
    guard let image = NSImage(contentsOfFile: path) else { print("  \(path): not readable"); continue }
    let start = Date()
    print(String(format: "  %@: %@, %.1f ms", (path as NSString).lastPathComponent, facts(image), Date().timeIntervalSince(start) * 1000))
}

print("Navigator")
do {
    typealias Geometry = NavigatorGeometry
    let view = CGSize(width: 1200, height: 800), photo = CGSize(width: 6000, height: 4000)
    let small = Geometry.picture(for: photo, in: view)!
    same(small, CGSize(width: 190, height: 127), "a photo, 190 points on its longer side")
    same(Geometry.picture(for: CGSize(width: 4000, height: 6000), in: view), CGSize(width: 127, height: 190), "upright")
    same(Geometry.picture(for: photo, in: CGSize(width: 900, height: 400)), CGSize(width: 120, height: 80), "in a low view, 30% of its height")
    check(Geometry.picture(for: photo, in: CGSize(width: 900, height: 150)) == nil, "in a view as low as a strip there is none")
    same(Geometry.picture(for: CGSize(width: 20000, height: 100), in: view), CGSize(width: 190, height: 8), "a strip can still be seen")
    let box = Geometry.box(for: small, in: view)
    same(box, CGRect(x: 1200 - 16 - 198, y: 800 - 16 - 135, width: 198, height: 135), "in the top right corner")
    same(Geometry.box(for: small, in: view, besides: [CGRect(x: 900, y: 100, width: 280, height: 690)]).maxX, 884, "to the left of the information panel")
    same(Geometry.box(for: small, in: view, besides: [CGRect(x: 900, y: 100, width: 280, height: 300)]), box, "a panel that does not reach it changes nothing")

    let half = CGRect(x: -600, y: -400, width: 2400, height: 1600)
    same(Geometry.partShown(of: half, in: view, on: CGSize(width: 200, height: 100)), CGRect(x: 50, y: 25, width: 100, height: 50), "twice as large as the view: the middle half")
    same(Geometry.partShown(of: CGRect(x: 0, y: -800, width: 2400, height: 1600), in: view, on: CGSize(width: 200, height: 100)), CGRect(x: 0, y: 50, width: 100, height: 50), "the top left quarter")
    same(Geometry.partShown(of: CGRect(x: -600, y: 200, width: 2400, height: 400), in: view, on: CGSize(width: 200, height: 40)), CGRect(x: 50, y: 0, width: 100, height: 40), "lower than the view: the whole height")
    let far = Geometry.partShown(of: CGRect(x: 1200 - 120000, y: 800 - 80000, width: 120000, height: 80000), in: view, on: small)
    check(far.width == 6 && far.height == 6 && far.maxX <= small.width && far.maxY <= small.height, "a hundred times as large: the frame can be seen, and is on the image")

    let size = CGSize(width: 2400, height: 1600)
    same(Geometry.origin(centering: CGPoint(x: 0.5, y: 0.5), of: size, in: view), CGPoint(x: -600, y: -400), "a click in the middle")
    same(Geometry.origin(centering: CGPoint(x: 0, y: 1), of: size, in: view), CGPoint(x: 0, y: -800), "in a corner: up to the edges")
    same(Geometry.origin(centering: CGPoint(x: 0.9, y: 0.4), of: CGSize(width: 2400, height: 400), in: view), CGPoint(x: -1200, y: 200), "the side that fits stays in the middle")
    for unit in [CGPoint(x: 0.3, y: 0.6), CGPoint(x: 0.5, y: 0.45)] {
        let part = Geometry.partShown(of: CGRect(origin: Geometry.origin(centering: unit, of: size, in: view), size: size), in: view, on: CGSize(width: 1000, height: 1000))
        check(abs(part.midX / 1000 - unit.x) < 1e-6 && abs(part.midY / 1000 - unit.y) < 1e-6, "the frame goes where the click was: \(unit)")
    }
}

print("Keys of the History menu")
final class MenuOwner: NSObject, NSMenuDelegate {
    var runs = 0
    @objc func goBack(_ sender: Any?) { runs += 1 }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let item = NSMenuItem(title: "Go Back", action: #selector(goBack(_:)), keyEquivalent: HistoryMenuDelegate.backKey)
        item.target = self
        menu.addItem(item)
    }
}
do {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    let owner = MenuOwner(), delegate = HistoryMenuDelegate(owner: owner)
    let bar = NSMenu(), title = NSMenuItem(title: "History", action: nil, keyEquivalent: ""), history = NSMenu(title: "History")
    history.delegate = delegate
    title.submenu = history
    bar.addItem(title)
    let commandLeft = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .function, .numericPad], timestamp: 0, windowNumber: 0, context: nil,
                                       characters: HistoryMenuDelegate.backKey, charactersIgnoringModifiers: HistoryMenuDelegate.backKey, isARepeat: false, keyCode: 123)!
    check(!bar.performKeyEquivalent(with: commandLeft) && owner.runs == 0, "never opened: Command and left arrow stays with the text")
    delegate.menuNeedsUpdate(history)
    check(history.items.first?.keyEquivalent == HistoryMenuDelegate.backKey, "open: the item shows its key")
    check(bar.performKeyEquivalent(with: commandLeft) && owner.runs == 1, "an item with its key would take it")
    delegate.menuDidClose(history)
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    check(!bar.performKeyEquivalent(with: commandLeft) && owner.runs == 1, "closed: Command and left arrow stays with the text")
}

print(failures == 0 ? "All checks passed" : "\(failures) checks failed")
exit(failures == 0 ? 0 : 1)
