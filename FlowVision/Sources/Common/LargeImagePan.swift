//
//  LargeImagePan.swift
//  Nami
//
//  Two fingers on the trackpad over the large image: they move an image larger than the view, in
//  every direction and with momentum, up to its edges. They never change image, unless the option
//  in the Features settings is on and the whole image is in view: then a horizontal gesture goes
//  to the next or the previous one, once per gesture. The mouse is in LargeImageZoom.swift, but
//  the movement it gives an image larger than the view is here too.
//  Until someone chooses, that option follows macOS: it is on where three fingers don't reach the apps.
//  No app types, so Tests/run_viewer_checks.py compiles it alone.
//

import Cocoa

enum LargeImagePan {

    /// A difference in size below this is rounding, not an image larger than the view.
    static let slack: CGFloat = 1

    /// How far one line of a wheel moves the image, as in FlowVision and in the scroll views of macOS.
    static let pointsPerLine: CGFloat = 10

    /// Whether a scroll event comes from a surface touched with the fingers: only those have
    /// phases. A wheel has none, even when a driver sends precise deltas.
    static func isTouch(precise: Bool, phase: NSEvent.Phase, momentum: NSEvent.Phase) -> Bool {
        precise && !(phase.isEmpty && momentum.isEmpty)
    }

    static func overflows(image: CGSize, view: CGSize) -> Bool {
        image.width > view.width + slack || image.height > view.height + slack
    }

    /// The new origin of an image of `size` at `origin`, moved by `delta` in a view of `view`
    /// size. An axis on which the image fits stays still; on the others the edge of the image
    /// stops at the edge of the view. An image already past an edge (a drag with the mouse can
    /// take it there) does not jump: it only moves back.
    static func origin(from origin: CGPoint, size: CGSize, view: CGSize, delta: CGVector) -> CGPoint {
        CGPoint(x: moved(origin.x, by: delta.dx, image: size.width, view: view.width),
                y: moved(origin.y, by: delta.dy, image: size.height, view: view.height))
    }

    private static func moved(_ position: CGFloat, by delta: CGFloat, image: CGFloat, view: CGFloat) -> CGFloat {
        guard image > view + slack, delta.isFinite else { return position }
        let low = min(view - image, position), high = max(0, position)
        return min(max(position + delta, low), high)
    }

    /// How far a wheel that changes image moves one larger than the view, in points of the view (y
    /// upwards): nil when the whole image is in view. A turn along an axis on which the image fits
    /// moves it along the other one, so that a wheel is enough to see all of it.
    static func wheelDelta(deltaX: CGFloat, deltaY: CGFloat, isPrecise: Bool, image: CGSize, view: CGSize) -> CGVector? {
        guard overflows(image: image, view: view) else { return nil }
        let turn = (abs(deltaX) > abs(deltaY) ? deltaX : deltaY) * (isPrecise ? 1 : pointsPerLine)
        let isWider = image.width > view.width + slack, isTaller = image.height > view.height + slack
        let isSideways = isWider && (!isTaller || abs(deltaX) > abs(deltaY))
        return isSideways ? CGVector(dx: turn, dy: 0) : CGVector(dx: 0, dy: -turn)
    }

    /// The new origin of an image that takes another size, with the point under the pointer kept
    /// still. As long as the image is where Nami puts it, it stays there: in the middle on an axis
    /// on which it fits, and without a gap at the edges of the view on the others. One dragged
    /// elsewhere is left where it is.
    static func origin(zooming old: CGRect, to size: CGSize, around point: CGPoint, view: CGSize) -> CGPoint {
        CGPoint(x: zoomed(old.minX, from: old.width, to: size.width, around: point.x, view: view.width),
                y: zoomed(old.minY, from: old.height, to: size.height, around: point.y, view: view.height))
    }

    private static func zoomed(_ position: CGFloat, from old: CGFloat, to new: CGFloat, around point: CGFloat, view: CGFloat) -> CGFloat {
        guard old > 0 else { return position }
        let anchored = point - (point - position) * new / old
        let isInPlace = old > view + slack
            ? position <= slack && position + old >= view - slack
            : abs(position + (old - view) / 2) <= slack
        guard isInPlace else { return anchored }
        return new > view ? min(max(anchored, view - new), 0) : (view - new) / 2
    }
}

/// The option that lets two fingers change image, before anyone has chosen: on only where three
/// fingers can't do it, because macOS keeps their swipe for itself.
enum TrackpadDefault {
    /// What the trackpad settings of macOS store when a horizontal swipe of three fingers goes to
    /// the apps ('Swipe between pages' with three fingers). 0 is off and 2 changes Space, which is
    /// how macOS comes.
    static let pagesValue = 1

    /// Whether three fingers reach the apps on every trackpad whose setting is known. With no
    /// setting at all macOS keeps the gesture.
    static func threeFingersReachApps(settings: [Int?]) -> Bool {
        let known = settings.compactMap { $0 }
        return !known.isEmpty && known.allSatisfy { $0 == pagesValue }
    }

    /// What the person chose; before any choice, on only where three fingers don't reach the apps.
    static func twoFingersChangeImage(chosen: Bool?, threeFingersReachApps: Bool) -> Bool {
        chosen ?? !threeFingersReachApps
    }
}

/// One gesture on the trackpad, from the first touch to the end of its momentum.
struct TrackpadScroll {

    enum Step: Equatable {
        case none
        /// Move the image by this much, in points of the view (y upwards).
        case pan(CGVector)
        /// Content on the left comes in: the previous image, the next one from right to left.
        case showLeft
        case showRight
    }

    /// Points of horizontal travel that change image: a deliberate stroke, not a slip.
    static let travelToSwitch: CGFloat = 50

    private var travel = CGVector.zero
    private var isSpent = false

    /// Closes the gesture: what is left of it, momentum included, does nothing. For a gesture
    /// that zoomed (Command, a mouse button) or that has just changed image.
    mutating func spend() { isSpent = true }

    mutating func step(deltaX: CGFloat, deltaY: CGFloat, phase: NSEvent.Phase, momentum: NSEvent.Phase,
                       canPan: Bool, canSwitch: Bool) -> Step {
        if phase.contains(.began) || phase.contains(.mayBegin) {
            travel = .zero
            isSpent = false
        }
        guard !isSpent else { return .none }
        if canPan { return deltaX == 0 && deltaY == 0 ? .none : .pan(CGVector(dx: deltaX, dy: -deltaY)) }
        guard canSwitch, momentum.isEmpty else { return .none }
        travel.dx += deltaX
        travel.dy += deltaY
        guard abs(travel.dx) >= Self.travelToSwitch, abs(travel.dx) > 2 * abs(travel.dy) else { return .none }
        isSpent = true
        return travel.dx > 0 ? .showLeft : .showRight
    }
}
