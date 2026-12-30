//
//  LargeImageZoom.swift
//  Nami
//
//  The mouse over the large image, as in Decent Image Viewer (Roccobot/userscripts). Up and down
//  zoom: a wheel in instant steps on round percentages, one for each click, a Magic Mouse without
//  steps, following the finger. The options of the Features settings let them change image. The
//  trackpad is in LargeImagePan.swift. Whatever the device, the zoom pauses at the fitted size and
//  at 100% (ZoomRests), as the options of the Viewer settings say.
//  No app types, so Tests/run_viewer_checks.py compiles it with LargeImagePan.swift alone.
//

import Cocoa

// MARK: - Which device

enum ScrollDevice {
    case wheel
    case magicMouse
    case trackpad
}

/// The fingers on the trackpad, as macOS reports them.
struct TrackpadTouches {
    /// Fingers that scroll are reported all the time: older news is of a gesture that ended
    /// without a word, as when another app comes to the front.
    static let patience: TimeInterval = 1

    private var count = 0
    private var time: TimeInterval = 0

    mutating func read(count: Int, at time: TimeInterval) {
        self.count = count
        self.time = time
    }

    func areThere(at time: TimeInterval) -> Bool {
        count > 0 && time - self.time < Self.patience
    }
}

/// Which device a scroll comes from. macOS gives a Magic Mouse and a trackpad the same scroll
/// events, but only the fingers on a trackpad reach the apps as touches: a scroll with phases and
/// no touches is of a Magic Mouse. Chrome tells them apart in the same way
/// (chrome_render_widget_host_view_mac_history_swiper.mm).
struct ScrollDeviceReader {
    /// The device of the gesture under way: its momentum has no touches any more.
    private var gesture = ScrollDevice.trackpad

    mutating func device(isTouch: Bool, phase: NSEvent.Phase, momentum: NSEvent.Phase, hasFingers: Bool) -> ScrollDevice {
        guard isTouch else { return .wheel }
        if phase.contains(.began) || phase.contains(.mayBegin) {
            gesture = hasFingers ? .trackpad : .magicMouse
        } else if momentum.isEmpty, hasFingers {
            gesture = .trackpad
        }
        return gesture
    }
}

// MARK: - What a scroll does

enum ScrollPlan: Equatable {
    case none
    /// Zoom by this many clicks of a wheel, in when positive.
    case clicks(Int)
    /// Zoom that follows a finger, by this many points, in when positive.
    case glide(CGFloat)
    /// Move the image by this much, in points of the view (y upwards).
    case pan(CGVector)
    case showPrevious
    case showNext
    /// Content on the left comes in: the previous image, the next one from right to left.
    case showLeft
    case showRight
    /// Go back by this many images, forward when negative: one for each click of a wheel.
    case browse(Int)
}

// MARK: - Where the zoom pauses

/// The sizes at which the zoom stops for a while: the one that fits the view and the actual size.
/// As ratios to the actual size, from the smallest.
struct ZoomRests: Equatable {
    /// Closer than this, on a logarithmic scale, the two would make one long pause: 100% stays.
    static let closest: CGFloat = 0.05
    /// A ratio this close to a rest is the rest: the sizes on screen go through a few divisions.
    static let tolerance: CGFloat = 1e-5

    let ratios: [CGFloat]
    /// The fitted size among them.
    let fit: CGFloat?

    init(fit: CGFloat? = nil, actualSize: Bool = true) {
        let fit = fit.flatMap { $0 > 0 && $0.isFinite && !(actualSize && abs(log($0)) < Self.closest) ? $0 : nil }
        self.fit = fit
        ratios = ([fit, actualSize ? 1 : nil].compactMap { $0 }).sorted()
    }

    func index(at ratio: CGFloat) -> Int? {
        ratios.firstIndex { abs(ratio / $0 - 1) < Self.tolerance }
    }

    /// The first rest met on the way from a size to another, the one it leaves excluded.
    func first(from start: CGFloat, to end: CGFloat) -> CGFloat? {
        let isUp = end > start
        let met = ratios.filter { isUp ? $0 > start * (1 + Self.tolerance) && $0 <= end : $0 < start * (1 - Self.tolerance) && $0 >= end }
        return isUp ? met.first : met.last
    }
}

// MARK: - Zoom of a wheel

/// Counts the clicks of a wheel.
struct WheelClicks {
    /// For a driver that turns the clicks into a smooth scroll: how many points make a step.
    static let pointsPerClick: CGFloat = 40
    /// A pause as long as this begins a new count.
    static let pause: TimeInterval = 0.6
    static let mostAtOnce = 8

    /// What one click weighs on this mouse: the least that has been seen.
    private var unit: Double = 0
    private var rest: CGFloat = 0
    private var time: TimeInterval = -.infinity

    /// The clicks of an event, positive upwards. `raw` is the movement before macOS accelerates
    /// it, 0 where it is not known: then the event is one click, whatever its delta says.
    mutating func count(deltaY: CGFloat, raw: Double, isPrecise: Bool, at time: TimeInterval) -> Int {
        guard deltaY != 0, deltaY.isFinite else { return 0 }
        let sign = deltaY > 0 ? 1 : -1
        if isPrecise {
            // The first event of a series is a click already, so the step comes at once
            if time - self.time > Self.pause || (rest != 0 && (rest > 0) != (deltaY > 0)) {
                rest = Self.pointsPerClick * CGFloat(sign)
            } else {
                rest += deltaY
            }
            self.time = time
            let clicks = (rest / Self.pointsPerClick).rounded(.towardZero)
            rest -= clicks * Self.pointsPerClick
            return min(max(Int(clicks), -Self.mostAtOnce), Self.mostAtOnce)
        }
        let weight = abs(raw)
        guard weight > 0, weight.isFinite else { return sign }
        if unit == 0 || weight < unit { unit = weight }
        return sign * min(max(Int((weight / unit).rounded()), 1), Self.mostAtOnce)
    }
}

/// The steps of a wheel: about 10% each, on round percentages, with 100% never jumped over.
enum ZoomSteps {
    static let stops: [CGFloat] = [
        2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 18, 20, 23, 25, 27, 30, 35, 40, 45, 50, 55, 60, 70, 75, 80, 90,
        100, 110, 125, 140, 150, 165, 180, 200, 225, 250, 275, 300, 325, 350, 400, 450, 500, 550, 600, 650, 700, 800, 900,
        1000, 1100, 1200, 1300, 1500, 1650, 1800, 2000, 2200, 2500, 2800, 3000, 3300, 3500, 4000]
    /// Beyond the stops.
    static let factor: CGFloat = 1.1
    /// A stop closer than this is skipped, or the step would not be seen: from 199% to 200%.
    static let leastUp: CGFloat = 0.05
    static let leastDown: CGFloat = 0.02

    static func next(from ratio: CGFloat, isUp: Bool) -> CGFloat {
        let percent = ratio * 100
        let stop = isUp ? stops.first { $0 >= percent * (1 + leastUp) } : stops.last { $0 <= percent * (1 - leastDown) }
        if let stop { return stop / 100 }
        return isUp ? ratio * factor : ratio / factor
    }

    /// The ratio to the actual size after some clicks: a click never jumps over a rest. An image
    /// already outside the range, as an icon that fills the window, never moves further out of it.
    static func ratio(after clicks: Int, from ratio: CGFloat, in range: ClosedRange<CGFloat>, rests: ZoomRests = ZoomRests()) -> CGFloat {
        guard ratio > 0, clicks != 0 else { return ratio }
        var target = ratio
        for _ in 0..<abs(clicks) { target = next(from: target, isUp: clicks > 0) }
        target = rests.first(from: ratio, to: target) ?? target
        return min(max(target, min(range.lowerBound, ratio)), max(range.upperBound, ratio))
    }
}

// MARK: - Zoom of a finger

/// The zoom that follows a finger, momentum included. The same stroke multiplies the size by the
/// same amount at any zoom, and at the rests the image holds for a while.
struct GlideZoom {
    /// Zoom for each point of the stroke, on a logarithmic scale. Measured by the author of Decent
    /// Image Viewer on a Magic Mouse 2: a quick stroke, about 700 points, makes the image 3.5 times
    /// as large, and a slow one 10 or 20% larger.
    static let sensitivity: CGFloat = 0.0018
    /// How far a stroke goes on, on each side of a rest, while the image stays there.
    static let strokeHold: CGFloat = 0.16
    /// The same for a pinch, whose whole travel is shorter.
    static let pinchHold: CGFloat = 0.1

    let hold: CGFloat
    /// A gesture that begins at 100% leaves it with no pause: a pinch does, while on a Magic Mouse
    /// a finger that only rests must not change the size. The fitted size is always left at once,
    /// as every image opens there.
    let leavesActualSizeAtOnce: Bool

    /// Where the gesture is: the logarithm of the zoom, with a stretch of `hold` on both sides of
    /// each rest.
    private var position: CGFloat = 0
    private var ratio: CGFloat = 0
    private var rests = ZoomRests()
    private var isBeginning = true

    static var stroke: GlideZoom { GlideZoom(hold: strokeHold, leavesActualSizeAtOnce: false) }
    static var pinch: GlideZoom { GlideZoom(hold: pinchHold, leavesActualSizeAtOnce: true) }

    init(hold: CGFloat, leavesActualSizeAtOnce: Bool) {
        self.hold = hold
        self.leavesActualSizeAtOnce = leavesActualSizeAtOnce
    }

    /// The middle of the hold of a rest.
    private func middle(_ index: Int) -> CGFloat {
        log(rests.ratios[index]) + hold * CGFloat(2 * index + 1 - rests.ratios.count)
    }

    private func position(of ratio: CGFloat) -> CGFloat {
        if let index = rests.index(at: ratio) { return middle(index) }
        let below = rests.ratios.filter { $0 < ratio }.count
        return log(ratio) + hold * CGFloat(2 * below - rests.ratios.count)
    }

    private func ratio(at position: CGFloat) -> CGFloat {
        for (index, rest) in rests.ratios.enumerated() {
            if position < middle(index) - hold { return exp(position - hold * CGFloat(2 * index - rests.ratios.count)) }
            if position <= middle(index) + hold { return rest }
        }
        return exp(position - hold * CGFloat(rests.ratios.count))
    }

    /// A new gesture: the finger has just touched the surface.
    mutating func begin() { isBeginning = true }

    /// The ratio to the actual size after a movement in points, from the one on screen now.
    mutating func move(by points: CGFloat, from shown: CGFloat, in range: ClosedRange<CGFloat>, rests: ZoomRests = ZoomRests()) -> CGFloat {
        move(logarithm: points * Self.sensitivity, from: shown, in: range, rests: rests)
    }

    /// The same after a movement that would multiply the size by its exponential.
    mutating func move(logarithm step: CGFloat, from shown: CGFloat, in range: ClosedRange<CGFloat>, rests: ZoomRests = ZoomRests()) -> CGFloat {
        guard shown > 0, step.isFinite, step != 0 else { return shown }
        let atRest = rests.index(at: shown)
        let leavesAtOnce = atRest.map { rests.ratios[$0] == rests.fit || leavesActualSizeAtOnce } ?? false
        // Something else changed the zoom since the last movement, or the window its fitted size
        if ratio == 0 || rests != self.rests || abs(shown / ratio - 1) > 1e-6 || (isBeginning && leavesAtOnce) {
            self.rests = rests
            position = position(of: shown)
            if leavesAtOnce { position += step > 0 ? hold : -hold }
        }
        isBeginning = false
        let start = position
        var end = start + step
        // One movement never jumps over the whole hold of a rest
        let met = rests.ratios.indices.filter { start <= middle($0) - hold && end >= middle($0) + hold || start >= middle($0) + hold && end <= middle($0) - hold }
            .filter { $0 != atRest }
        if let first = step > 0 ? met.first : met.last { end = middle(first) }
        let low = position(of: min(range.lowerBound, shown)), high = position(of: max(range.upperBound, shown))
        position = min(max(end, low), high)
        ratio = ratio(at: position)
        return ratio
    }
}

/// What the finger on a Magic Mouse does over the large image.
enum MagicMouseUse: String {
    /// Up and down zoom, sideways nothing.
    case zoom
    /// Sideways changes image, up and down zoom.
    case sideways
    /// Up and down change image.
    case upAndDown
}

/// One gesture on a Magic Mouse, from the first touch to the end of its momentum.
struct MagicMouseScroll {
    /// Points of travel that tell a sideways stroke from an upright one.
    static let travelToChoose: CGFloat = 4

    private enum Axis { case sideways, upright }

    private var travel = CGVector.zero
    private var axis: Axis?
    private var isSpent = false

    /// Closes the gesture for what changes or moves the image: it has just changed image, or it
    /// zoomed with Command or with a button of the mouse.
    mutating func spend() { isSpent = true }

    mutating func step(deltaX: CGFloat, deltaY: CGFloat, phase: NSEvent.Phase, momentum: NSEvent.Phase,
                       use: MagicMouseUse, canPan: Bool) -> ScrollPlan {
        if phase.contains(.began) || phase.contains(.mayBegin) { self = MagicMouseScroll() }
        if use == .zoom { return deltaY == 0 ? .none : .glide(deltaY) }

        if use == .upAndDown {
            guard !isSpent else { return .none }
            if canPan { return deltaX == 0 && deltaY == 0 ? .none : .pan(CGVector(dx: deltaX, dy: -deltaY)) }
            guard momentum.isEmpty else { return .none }
            travel.dx += deltaX
            travel.dy += deltaY
            guard abs(travel.dy) >= TrackpadScroll.travelToSwitch, abs(travel.dy) > 2 * abs(travel.dx) else { return .none }
            isSpent = true
            return travel.dy > 0 ? .showPrevious : .showNext
        }

        // The gesture is sideways or upright from its first points to its end: a stroke that
        // changes image must not zoom as well.
        if axis == nil {
            travel.dx += deltaX
            travel.dy += deltaY
            guard max(abs(travel.dx), abs(travel.dy)) >= Self.travelToChoose else { return .none }
            axis = abs(travel.dx) > abs(travel.dy) ? .sideways : .upright
            if axis == .upright { return .glide(travel.dy) }
        } else if axis == .upright {
            return deltaY == 0 ? .none : .glide(deltaY)
        } else {
            travel.dx += deltaX
        }
        guard !isSpent, momentum.isEmpty, abs(travel.dx) >= TrackpadScroll.travelToSwitch else { return .none }
        isSpent = true
        return travel.dx > 0 ? .showLeft : .showRight
    }
}
