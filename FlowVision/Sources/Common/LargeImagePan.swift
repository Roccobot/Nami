//
//  LargeImagePan.swift
//  Nami
//
//  Two fingers on the trackpad over the large image: they move an image larger than the view, in
//  every direction and with momentum, up to its edges. They never change image, unless the option
//  in the Actions settings is on and the whole image is in view: then a horizontal gesture goes
//  to the next or the previous one, once per gesture. The wheel of a mouse is not handled here.
//  No app types, so Tests/run_viewer_checks.py compiles it alone.
//

import Cocoa

enum LargeImagePan {

    /// A difference in size below this is rounding, not an image larger than the view.
    static let slack: CGFloat = 1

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
