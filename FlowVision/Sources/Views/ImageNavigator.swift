//
//  ImageNavigator.swift
//  Nami
//
//  The navigator of the large view, as in DIV and in Aomidori: a small copy of an image larger
//  than the view, with a frame on the part in view. A click or a drag brings the view there. The
//  large view shows it and keeps it in step (LargeImageNavigator.swift).
//  No app types, so Tests/run_viewer_checks.py compiles it alone.
//

import Cocoa

enum NavigatorGeometry {
    /// The longer side of the small image.
    static let longSide: CGFloat = 190
    /// In a small view, as much of its shorter side: the arrows at the sides stay clear.
    static let shareOfView: CGFloat = 0.3
    /// Below this the navigator is not worth its place.
    static let leastLongSide: CGFloat = 48
    /// An image as thin as a line keeps a side that can be seen.
    static let leastShortSide: CGFloat = 8
    /// Between the small image and the edge of the box.
    static let padding: CGFloat = 4
    /// Between the box and the edges of the view.
    static let margin: CGFloat = 16
    /// The frame on the part in view never gets smaller.
    static let leastFrame: CGFloat = 6

    /// The size of the small image; nil when the view is too small for a navigator.
    static func picture(for image: CGSize, in view: CGSize) -> CGSize? {
        let long = min(longSide, (min(view.width, view.height) * shareOfView).rounded(.down))
        guard long >= leastLongSide, image.width > 0, image.height > 0 else { return nil }
        let ratio = long / max(image.width, image.height)
        return CGSize(width: max((image.width * ratio).rounded(), leastShortSide),
                      height: max((image.height * ratio).rounded(), leastShortSide))
    }

    /// Where the box goes in the view (y upwards): in the top right corner, below what covers the
    /// top of the view, and to the left of what is there already.
    static func box(for picture: CGSize, in view: CGSize, below covered: CGFloat = 0, besides taken: [CGRect] = []) -> CGRect {
        var box = CGRect(x: view.width - margin - picture.width - padding * 2,
                         y: view.height - covered - margin - picture.height - padding * 2,
                         width: picture.width + padding * 2, height: picture.height + padding * 2)
        for other in taken where other.intersects(box) {
            box.origin.x = max(margin, min(box.minX, other.minX - margin - box.width))
        }
        return box
    }

    /// The part of the image in view, on the small image (y upwards), for an image at `frame` in a
    /// view of `view` size.
    static func partShown(of frame: CGRect, in view: CGSize, on picture: CGSize) -> CGRect {
        guard frame.width > 0, frame.height > 0 else { return CGRect(origin: .zero, size: picture) }
        func side(_ start: CGFloat, _ length: CGFloat, _ view: CGFloat, _ picture: CGFloat) -> (CGFloat, CGFloat) {
            let low = min(max(-start / length, 0), 1), high = min(max((view - start) / length, 0), 1)
            let size = min(max((high - low) * picture, leastFrame), picture)
            // A frame made larger grows around its middle, and stays on the image
            return (min(max((low + high) / 2 * picture - size / 2, 0), picture - size), size)
        }
        let (x, width) = side(frame.minX, frame.width, view.width, picture.width)
        let (y, height) = side(frame.minY, frame.height, view.height, picture.height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// The origin of an image of `image` size with the point `unit` of it (0...1, y upwards) in the
    /// middle of the view, or as close to it as the edges of the image allow. On an axis on which
    /// the image fits, it goes in the middle.
    static func origin(centering unit: CGPoint, of image: CGSize, in view: CGSize) -> CGPoint {
        func side(_ unit: CGFloat, _ image: CGFloat, _ view: CGFloat) -> CGFloat {
            guard image > view else { return (view - image) / 2 }
            return min(max(view / 2 - min(max(unit, 0), 1) * image, view - image), 0)
        }
        return CGPoint(x: side(unit.x, image.width, view.width), y: side(unit.y, image.height, view.height))
    }
}

/// The box with the small image. It does not know the large view: it says which point of the image
/// was clicked, and shows the part it is told.
final class ImageNavigator: NSView {
    static let ground = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 184.0 / 255)
    static let frameColor = CGColor(srgbRed: 1, green: 78.0 / 255, blue: 78.0 / 255, alpha: 1)

    /// Called with the point clicked, 0...1 from the bottom left corner of the image.
    var onChoice: ((CGPoint) -> Void)?
    /// The checkerboard behind an image with transparent pixels.
    let board = CheckerboardView(tileSide: 6, opacity: 1)

    private let picture = NSView()
    private let part = NSView()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = Self.ground
        layer?.cornerRadius = 8
        layer?.masksToBounds = false
        shadow = {
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
            shadow.shadowOffset = NSSize(width: 0, height: -2)
            shadow.shadowBlurRadius = 10
            return shadow
        }()

        picture.wantsLayer = true
        picture.layer?.cornerRadius = 4
        picture.layer?.masksToBounds = true
        picture.layer?.contentsGravity = .resize
        picture.layer?.minificationFilter = .trilinear
        board.cornerRadius = 4
        part.wantsLayer = true
        part.layer?.borderColor = Self.frameColor
        part.layer?.borderWidth = 2
        part.layer?.cornerRadius = 2
        [board, picture, part].forEach(addSubview)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The small image, already turned and flipped as the large one.
    var image: NSImage? {
        didSet {
            guard image !== oldValue else { return }
            withoutAnimation { picture.layer?.contents = image.map { $0.layerContents(forContentsScale: $0.recommendedLayerContentsScale(window?.backingScaleFactor ?? 2)) } }
        }
    }

    /// The part in view, on the small image.
    private(set) var shown = CGRect.zero
    /// Where the small image is in the box.
    var pictureFrame: CGRect { bounds.insetBy(dx: NavigatorGeometry.padding, dy: NavigatorGeometry.padding) }

    /// Puts the box and the frame in their places, in one step.
    func place(_ box: CGRect, showing shown: CGRect) {
        withoutAnimation {
            if frame != box { frame = box }
            if picture.frame != pictureFrame { picture.frame = pictureFrame }
            if !board.isHidden { board.place(pictureFrame, anchor: nil) }
            self.shown = shown
            part.frame = shown.offsetBy(dx: pictureFrame.minX, dy: pictureFrame.minY)
        }
    }

    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    // MARK: Pointer

    // The whole box is one control. The other events, as the scrolls and the right click, go on to
    // the large view.
    override func hitTest(_ point: NSPoint) -> NSView? {
        !isHidden && frame.contains(point) ? self : nil
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) { choose(event) }
    override func mouseDragged(with event: NSEvent) { choose(event) }
    override func mouseUp(with event: NSEvent) {}

    private func choose(_ event: NSEvent) {
        let place = pictureFrame, point = convert(event.locationInWindow, from: nil)
        guard place.width > 0, place.height > 0 else { return }
        onChoice?(CGPoint(x: min(max((point.x - place.minX) / place.width, 0), 1),
                          y: min(max((point.y - place.minY) / place.height, 0), 1)))
    }
}
