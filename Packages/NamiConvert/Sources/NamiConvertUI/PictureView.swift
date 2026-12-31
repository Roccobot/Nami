import AppKit
import SwiftUI
import NamiConvertCore

/// Where a picture goes in an area, at a zoom and around a center. A zoom of 1 shows a pixel of the
/// picture in a pixel of the screen.
struct PictureGeometry: Equatable {
    /// Size of the whole picture, in pixels.
    var picture: CGSize
    /// Size of the area, in points.
    var area: CGSize
    /// Pixels of the screen in a point.
    var backing: CGFloat

    /// The space left around a picture shown whole, in points.
    static let margin: CGFloat = 10
    static let maxZoom: CGFloat = 4
    /// The choices of the menu.
    static let steps: [CGFloat] = [0.25, 0.5, 1, 2, 3, 4]

    private var isEmpty: Bool { picture.width < 1 || picture.height < 1 || area.width < 1 || area.height < 1 || backing <= 0 }

    /// The zoom that shows the whole picture.
    var fit: CGFloat {
        guard !isEmpty else { return 1 }
        let room = CGSize(width: max(area.width - 2 * Self.margin, 1), height: max(area.height - 2 * Self.margin, 1))
        return min(room.width * backing / picture.width, room.height * backing / picture.height, Self.maxZoom)
    }

    /// The smallest zoom: the whole picture, or its real size when that is smaller still.
    var minZoom: CGFloat { min(fit, 1) }

    func clamped(_ zoom: CGFloat) -> CGFloat { min(max(zoom, minZoom), Self.maxZoom) }

    /// Size of the picture on the screen, in points.
    func size(_ zoom: CGFloat) -> CGSize {
        guard !isEmpty else { return .zero }
        return CGSize(width: picture.width * zoom / backing, height: picture.height * zoom / backing)
    }

    /// The center of the area as a share of the picture, kept where no empty strip appears at a side of
    /// a picture larger than the area. A side that fits is centered.
    func clamped(_ center: CGPoint, zoom: CGFloat) -> CGPoint {
        let size = self.size(zoom)
        func share(_ value: CGFloat, _ length: CGFloat, _ room: CGFloat) -> CGFloat {
            guard length > room, length > 0 else { return 0.5 }
            let half = room / 2 / length
            return min(max(value, half), 1 - half)
        }
        return CGPoint(x: share(center.x, size.width, area.width), y: share(center.y, size.height, area.height))
    }

    /// The place of the picture in the area. The origin is at the top left.
    func frame(zoom: CGFloat, center: CGPoint) -> CGRect {
        let size = self.size(zoom), c = clamped(center, zoom: zoom)
        return CGRect(x: area.width / 2 - c.x * size.width, y: area.height / 2 - c.y * size.height, width: size.width, height: size.height)
    }

    /// The center that keeps the point of the picture under `point` where it is, from a zoom to another.
    func center(_ center: CGPoint, from old: CGFloat, to new: CGFloat, keeping point: CGPoint) -> CGPoint {
        let before = frame(zoom: old, center: center)
        guard before.width > 0, before.height > 0 else { return center }
        let share = CGPoint(x: (point.x - before.minX) / before.width, y: (point.y - before.minY) / before.height)
        let size = self.size(new)
        return clamped(CGPoint(x: share.x + (area.width / 2 - point.x) / size.width, y: share.y + (area.height / 2 - point.y) / size.height), zoom: new)
    }

    /// The next choice of the menu above or below a zoom.
    func step(from zoom: CGFloat, up: Bool) -> CGFloat {
        let known = Self.steps.filter { $0 >= minZoom }
        // A zoom a hair away from a choice counts as that choice.
        let next = up ? known.first { $0 > zoom * 1.01 } : known.last { $0 < zoom * 0.99 }
        return next ?? (up ? Self.maxZoom : minZoom)
    }
}

/// The picture, larger or smaller, dragged or scrolled to the part to look at.
struct PictureView: NSViewRepresentable {
    let image: CGImage
    /// What the picture is of: another file starts from the center.
    let source: URL?
    /// Size of the whole picture: `image` can be a reduced copy.
    let pixelSize: CGSize
    let isTransparent: Bool
    /// Nil shows the whole picture.
    @Binding var zoom: CGFloat?
    let label: String

    func makeNSView(context: Context) -> Backed { Backed(ground: ConverterLooks.makeGround?()) }

    func updateNSView(_ view: Backed, context: Context) {
        let area = view.area
        area.onZoom = { zoom = $0 }
        area.show(image, source: source, pixelSize: pixelSize, isTransparent: isTransparent, zoom: zoom)
        area.setAccessibilityLabel(label)
    }

    static func dismantleNSView(_ view: Backed, coordinator: Void) { view.area.ground?.show(nil, in: .zero) }

    /// The area of the picture over the ground of the app, both as large as the space there is.
    final class Backed: NSView {
        let area = Area()

        init(ground: PreviewGround?) {
            super.init(frame: .zero)
            wantsLayer = true
            area.ground = ground
            if let ground = ground { fill(with: ground) }
            fill(with: area)
        }

        private func fill(with view: NSView) {
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override var mouseDownCanMoveWindow: Bool { false }
    }

    final class Area: NSView {
        var onZoom: ((CGFloat?) -> Void)?
        /// What is seen behind the picture. Without it the area draws squares of its own.
        weak var ground: PreviewGround?
        private var image: CGImage?
        private var source: URL?
        private var pixelSize = CGSize.zero
        private var isTransparent = false
        private var zoom: CGFloat?
        private var center = CGPoint(x: 0.5, y: 0.5)
        private var isPanning = false

        override init(frame: NSRect) {
            super.init(frame: frame)
            setAccessibilityElement(true)
            setAccessibilityRole(.image)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override var isFlipped: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }

        private var geometry: PictureGeometry {
            PictureGeometry(picture: pixelSize, area: bounds.size, backing: window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
        }
        private var currentZoom: CGFloat { zoom.map(geometry.clamped) ?? geometry.fit }
        private var canPan: Bool {
            let size = geometry.size(currentZoom)
            return size.width > bounds.width + 0.5 || size.height > bounds.height + 0.5
        }

        func show(_ image: CGImage, source: URL?, pixelSize: CGSize, isTransparent: Bool, zoom: CGFloat?) {
            if source != self.source || zoom == nil { center = CGPoint(x: 0.5, y: 0.5) }
            guard image !== self.image || source != self.source || pixelSize != self.pixelSize || isTransparent != self.isTransparent || zoom != self.zoom else { return }
            self.image = image; self.source = source; self.pixelSize = pixelSize; self.isTransparent = isTransparent; self.zoom = zoom
            center = geometry.clamped(center, zoom: currentZoom)
            refresh()
        }

        private func refresh() {
            redraw()
            window?.invalidateCursorRects(for: self)
        }

        private func redraw() {
            needsDisplay = true
            guard let ground = ground else { return }
            // The ground has its origin at the bottom left, the geometry at the top left.
            let frame = geometry.frame(zoom: currentZoom, center: center)
            ground.show(image, in: CGRect(x: frame.minX, y: bounds.height - frame.maxY, width: frame.width, height: frame.height))
        }

        override func setFrameSize(_ size: NSSize) { super.setFrameSize(size); refresh() }
        override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); refresh() }

        // MARK: Drawing

        private static let squares: NSColor = {
            let side: CGFloat = 8
            let tile = NSImage(size: NSSize(width: side * 2, height: side * 2), flipped: false) { rect in
                NSColor(white: 0.93, alpha: 1).setFill()
                rect.fill()
                NSColor(white: 0.8, alpha: 1).setFill()
                NSRect(x: 0, y: 0, width: side, height: side).fill()
                NSRect(x: side, y: side, width: side, height: side).fill()
                return true
            }
            return NSColor(patternImage: tile)
        }()

        override func draw(_ dirtyRect: NSRect) {
            if isTransparent, ground == nil {
                Self.squares.setFill()
                bounds.fill()
            }
            guard let image = image, let context = NSGraphicsContext.current?.cgContext else { return }
            let zoom = currentZoom
            let frame = geometry.frame(zoom: zoom, center: center)
            guard frame.width > 0, frame.height > 0 else { return }
            // Only the pixels in the area are drawn: at 400% the whole picture would be huge.
            let scaleX = CGFloat(image.width) / frame.width, scaleY = CGFloat(image.height) / frame.height
            let seen = frame.intersection(bounds)
            guard !seen.isNull else { return }
            let pixels = CGRect(x: (seen.minX - frame.minX) * scaleX, y: (seen.minY - frame.minY) * scaleY,
                                width: seen.width * scaleX, height: seen.height * scaleY)
                .insetBy(dx: -2, dy: -2).integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let part = image.cropping(to: pixels) else { return }
            let place = CGRect(x: frame.minX + pixels.minX / scaleX, y: frame.minY + pixels.minY / scaleY,
                               width: pixels.width / scaleX, height: pixels.height / scaleY)
            context.saveGState()
            context.clip(to: bounds)
            // From 200% the pixels are shown as they are.
            context.interpolationQuality = zoom >= 2 ? .none : .high
            context.translateBy(x: place.minX, y: place.maxY)
            context.scaleBy(x: 1, y: -1)
            context.draw(part, in: CGRect(origin: .zero, size: place.size))
            context.restoreGState()
        }

        // MARK: Zoom and position

        private func setZoom(_ wanted: CGFloat, around point: CGPoint) {
            let g = geometry, old = currentZoom, new = g.clamped(wanted)
            guard new != old else { return }
            center = g.center(center, from: old, to: new, keeping: point)
            // Back to the whole picture, the picture follows the size of the area again.
            zoom = new <= g.fit * 1.0001 && g.fit <= 1 ? nil : new
            refresh()
            onZoom?(zoom)
        }

        private func pan(by delta: CGSize) {
            let g = geometry, size = g.size(currentZoom)
            guard size.width > 0, size.height > 0 else { return }
            center = g.clamped(CGPoint(x: center.x - delta.width / size.width, y: center.y - delta.height / size.height), zoom: currentZoom)
            redraw()
        }

        private func point(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

        override func magnify(with event: NSEvent) { setZoom(currentZoom * (1 + event.magnification), around: point(event)) }
        override func smartMagnify(with event: NSEvent) { toggle(around: point(event)) }

        /// The wheel of a mouse changes the zoom; two fingers on a trackpad move the picture.
        override func scrollWheel(with event: NSEvent) {
            if event.hasPreciseScrollingDeltas, !event.modifierFlags.contains(.command) {
                guard canPan else { return super.scrollWheel(with: event) }
                pan(by: CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
            } else {
                let turns = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 40 : event.scrollingDeltaY
                guard turns != 0 else { return }
                setZoom(currentZoom * pow(1.12, min(max(turns, -4), 4)), around: point(event))
            }
        }

        private func toggle(around point: CGPoint) {
            if zoom == nil {
                setZoom(geometry.fit == 1 ? 2 : 1, around: point)
            } else {
                zoom = nil
                center = CGPoint(x: 0.5, y: 0.5)
                refresh()
                onZoom?(nil)
            }
        }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { return toggle(around: point(event)) }
            guard canPan else { return }
            isPanning = true
            NSCursor.closedHand.push()
        }

        override func mouseDragged(with event: NSEvent) {
            if isPanning { pan(by: CGSize(width: event.deltaX, height: event.deltaY)) }
        }

        override func mouseUp(with event: NSEvent) {
            if isPanning { isPanning = false; NSCursor.pop() }
        }

        override func resetCursorRects() { if canPan { addCursorRect(bounds, cursor: .openHand) } }
    }
}

extension CGImage {
    /// Some part of the picture lets the ground through. It is read from a small copy.
    var showsGround: Bool {
        switch alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: break
        }
        let side = 256, w = min(width, side), h = min(height, side)
        var alpha = [UInt8](repeating: 0, count: w * h)
        let drawn = alpha.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(self, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn && alpha.contains { $0 < 250 }
    }
}
