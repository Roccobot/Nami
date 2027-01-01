import AppKit
import NamiAnnotateCore
import NamiConvertUI

/// The picture with its marks: it zooms and moves as in the viewer, and the pointer draws on it.
final class StageView: NSView {
    let session: AnnotateSession
    /// The zoom changed.
    var onZoom: (() -> Void)?
    /// The menu of a mark or, without one, of the picture.
    var makeMenu: ((Mark?) -> NSMenu)?
    /// Files dropped on the picture.
    var onDrop: (([URL]) -> Void)?

    private let ground = ConverterLooks.makeGround?()
    private let canvas = Canvas()
    private var words: WordsField?

    /// Place of the picture, in points of this view, with y upwards.
    private(set) var imageRect = CGRect.zero
    private var isFitted = true
    private var viewport: Viewport?
    private var needsScene = false
    private var restTimer: Timer?
    private var lastSize = CGSize.zero

    /// Space is held: the pointer moves the view.
    var holdsHand = false { didSet { if holdsHand != oldValue { updateCursor() } } }
    private var panFrom: (pointer: CGPoint, origin: CGPoint)?

    private var devices = ScrollDeviceReader()
    private var clicks = WheelClicks()
    private var stroke = GlideZoom.stroke
    private var pinch = GlideZoom.pinch
    private var fingers = TrackpadTouches()

    private static let margin: CGFloat = 14

    init(session: AnnotateSession) {
        self.session = session
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        allowedTouchTypes = [.indirect]
        if let ground = ground { addSubview(ground) }
        addSubview(canvas)
        registerForDraggedTypes([.fileURL])
        session.onPhoto = { [weak self] in
            guard let self = self else { return }
            self.viewport = nil
            self.editor?.onDraw = { [weak self] in self?.refresh() }
            if self.imageRect == .zero, self.bounds.width > 0 { self.zoomToFit() }
            self.refresh()
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(session.url.lastPathComponent)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { false }
    private var editor: Editor? { session.editor }
    private var backing: CGFloat { window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2 }

    // MARK: Places

    /// Points of the view for a unit of the marks.
    private var scale: CGFloat { imageRect.width / max(session.photo?.frame.width ?? 1, 1e-9) }
    func unit(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - imageRect.minX) / scale, y: (imageRect.maxY - p.y) / scale) }
    func point(_ u: CGPoint) -> CGPoint { CGPoint(x: imageRect.minX + u.x * scale, y: imageRect.maxY - u.y * scale) }
    private func rect(_ r: CGRect) -> CGRect {
        CGRect(x: imageRect.minX + r.minX * scale, y: imageRect.maxY - r.maxY * scale, width: r.width * scale, height: r.height * scale)
    }

    // MARK: Zoom

    /// Size of the picture at 100%, in points.
    private var actualSize: CGSize {
        guard let size = session.source?.pixelSize else { return CGSize(width: 1, height: 1) }
        let k = AnnotateHost.usesLogicalPixels() ? 1 : backing
        return CGSize(width: size.width / k, height: size.height / k)
    }

    /// The zoom, where 1 is the actual size.
    var ratio: CGFloat { imageRect.width / max(actualSize.width, 1e-9) }

    private var fitRatio: CGFloat {
        let size = actualSize, room = bounds.insetBy(dx: Self.margin, dy: Self.margin)
        guard room.width > 0, room.height > 0 else { return 1 }
        return min(1, room.width / size.width, room.height / size.height)
    }

    private var range: ClosedRange<CGFloat> { min(0.5, 32 / max(actualSize.width, actualSize.height))...64 }

    func zoomToFit() {
        isFitted = true
        let size = actualSize, k = fitRatio, w = size.width * k, h = size.height * k
        place(CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h))
        refresh()
        onZoom?()
    }

    func zoom(to ratio: CGFloat, around p: CGPoint? = nil) {
        guard session.photo != nil, ratio > 0, ratio.isFinite else { return }
        let size = CGSize(width: actualSize.width * ratio, height: actualSize.height * ratio), p = p ?? CGPoint(x: bounds.midX, y: bounds.midY)
        isFitted = abs(ratio / fitRatio - 1) < ZoomRests.tolerance
        place(CGRect(origin: LargeImagePan.origin(zooming: imageRect, to: size, around: p, view: bounds.size), size: size))
        follow()
        onZoom?()
    }

    func step(isUp: Bool) { zoom(to: ZoomSteps.ratio(after: isUp ? 1 : -1, from: ratio, in: range, rests: rests)) }
    private var rests: ZoomRests { ZoomRests(fit: fitRatio) }

    private func pan(_ d: CGVector) {
        place(CGRect(origin: LargeImagePan.origin(from: imageRect.origin, size: imageRect.size, view: bounds.size, delta: d), size: imageRect.size))
        follow()
    }

    /// The top left corner is on a whole pixel, so that the images of the marks are not blurred.
    private func place(_ r: CGRect) {
        let top = (r.maxY * backing).rounded() / backing
        imageRect = CGRect(x: (r.minX * backing).rounded() / backing, y: top - r.height, width: r.width, height: r.height)
        editor?.scale = scale
        editor?.visible = CGRect(around: [unit(CGPoint(x: bounds.minX, y: bounds.maxY)), unit(CGPoint(x: bounds.maxX, y: bounds.minY))])
    }

    /// While the view moves the images of the marks move with it; they are drawn again when it rests.
    private func follow() {
        needsLayout = true
        words?.place(in: self)
        restTimer?.invalidate()
        let timer = Timer(timeInterval: 0.1, repeats: false) { [weak self] _ in
            self?.viewport = nil
            self?.refresh()
        }
        restTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    // MARK: Drawing

    func refresh() {
        needsScene = true
        needsLayout = true
    }

    override func layout() {
        super.layout()
        ground?.frame = bounds
        canvas.frame = bounds
        guard session.photo != nil else { return }
        if bounds.size != lastSize {
            let old = lastSize
            lastSize = bounds.size
            if isFitted || old == .zero { zoomToFit() } else {
                place(imageRect.offsetBy(dx: (bounds.width - old.width) / 2, dy: (bounds.height - old.height) / 2))
            }
            viewport = nil
            needsScene = true
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        showPhoto()
        showMarks()
        showChrome()
        CATransaction.commit()
        updateWords()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        viewport = nil
        place(imageRect)
        refresh()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    /// The part of the picture that is seen, in units.
    private var seen: CGRect {
        guard let frame = session.photo?.frame else { return .null }
        return (editor?.visible ?? .null).intersection(CGRect(origin: .zero, size: frame))
    }

    private static let largest = 8_192

    private func showPhoto() {
        guard let photo = session.photo else { return }
        let level = photo.pyramid.level(side: scale * backing), isHuge = max(level.width, level.height) > Self.largest
        let whole = isHuge ? photo.pyramid.levels.first { max($0.width, $0.height) <= Self.largest } ?? level : level
        let isSharp = ratio > 1 && AnnotateHost.sharpensPixels()
        canvas.photo.show(whole, in: imageRect, isSharp: isSharp)
        // Of a picture larger than what the screen can hold, only the part that is seen has all its pixels.
        let area = seen
        if isHuge, !area.isNull, !area.isEmpty {
            let k = CGFloat(max(level.width, level.height))
            let crop = CGRect(x: area.minX * k, y: area.minY * k, width: area.width * k, height: area.height * k).integral
                .intersection(CGRect(x: 0, y: 0, width: level.width, height: level.height))
            if viewport == nil || canvas.detail.contents == nil, let part = level.cropping(to: crop) {
                canvas.detail.show(part, in: .zero, isSharp: isSharp)
                detailArea = CGRect(x: crop.minX / k, y: crop.minY / k, width: crop.width / k, height: crop.height / k)
            }
            canvas.detail.frame = rect(detailArea)
        } else {
            canvas.detail.contents = nil
        }
        ground?.show(photo.hasAlpha ? whole : nil, in: imageRect)
    }
    private var detailArea = CGRect.zero

    private func showMarks() {
        guard let editor = editor, let scene = session.scene else { return }
        let area = seen
        guard !area.isNull, area.width > 0, area.height > 0 else { return canvas.show([]) { _ in .zero } }
        let pixels = scale * backing
        if let v = viewport, !v.region.insetBy(dx: -1 / pixels, dy: -1 / pixels).contains(area) { viewport = nil }
        if viewport == nil {
            // Some more than what is seen, to move the view without drawing at every step.
            let spare = bounds.insetBy(dx: Self.margin, dy: Self.margin).contains(imageRect) ? 0 : 0.15
            let region = area.insetBy(dx: -area.width * spare, dy: -area.height * spare).intersection(CGRect(origin: .zero, size: session.photo!.frame))
            viewport = Viewport(scale: pixels, region: region)
            needsScene = true
        }
        if needsScene, let viewport = viewport {
            needsScene = false
            var active = Set(editor.selection)
            if let id = editor.typing { active.insert(id) }
            result = scene.draw(editor.marks, active: active, in: viewport, hiding: editor.typing, isMoving: editor.isChanging)
        }
        canvas.photo.isHidden = result?.hasPhoto == true
        canvas.detail.isHidden = canvas.photo.isHidden
        canvas.show(result?.sheets ?? []) { rect($0) }
    }
    private var result: Scene.Result?

    private static let handle: CGFloat = 5.5

    private func showChrome() {
        guard let editor = editor, let photo = session.photo else { return }
        let accent = NSColor.controlAccentColor.cgColor, frames = CGMutablePath(), dots = CGMutablePath(), guides = CGMutablePath()
        for id in editor.selection where id != editor.typing {
            guard let m = editor.mark(id), !m.isHidden else { continue }
            if editor.handled?.id == id {
                switch m.kind {
                case .line, .arrow: break
                case .freehand: frames.addRect(rect(CGRect(around: m.points)))
                default: frames.addLines(between: m.corners.map(point)); frames.closeSubpath()
                }
                for (_, p) in editor.handles {
                    let c = point(p)
                    dots.addEllipse(in: CGRect(x: c.x - Self.handle, y: c.y - Self.handle, width: 2 * Self.handle, height: 2 * Self.handle))
                }
            } else {
                frames.addRect(rect(m.extent))
            }
        }
        for g in editor.guides {
            let a = g.axis == .vertical ? CGPoint(x: g.position, y: 0) : CGPoint(x: 0, y: g.position)
            let b = g.axis == .vertical ? CGPoint(x: g.position, y: photo.frame.height) : CGPoint(x: photo.frame.width, y: g.position)
            guides.move(to: point(a))
            guides.addLine(to: point(b))
        }
        canvas.frames.path = frames
        canvas.frames.strokeColor = accent
        canvas.dots.path = dots
        canvas.dots.fillColor = accent
        canvas.guides.path = guides
        canvas.guides.strokeColor = accent
        canvas.marquee.path = editor.marquee.map { CGPath(rect: rect($0), transform: nil) }
        canvas.marquee.strokeColor = accent
        canvas.marquee.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor
        showGhost()
    }

    /// The part of an image that is cropped away is seen while the crop changes.
    private func showGhost() {
        guard let editor = editor, let m = editor.mark(editor.cropping), let image = editor.pictures[m.picture] else {
            canvas.ghost.contents = nil
            return
        }
        let w = m.size.width / m.crop.width, h = m.size.height / m.crop.height
        let middle = m.outside(CGPoint(x: (0.5 - m.crop.midX) * w, y: (0.5 - m.crop.midY) * h))
        canvas.ghost.contents = image.level(side: max(w, h) * scale * backing)
        canvas.ghost.bounds = CGRect(x: 0, y: 0, width: w * scale, height: h * scale)
        canvas.ghost.position = point(middle)
        canvas.ghost.setAffineTransform(CGAffineTransform(rotationAngle: -m.angle * .pi / 180))
    }

    // MARK: Words

    private func updateWords() {
        guard let editor = editor, let id = editor.typing, editor.mark(id) != nil else {
            if let field = words {
                words = nil
                let hadFocus = window?.firstResponder === field.text
                field.removeFromSuperview()
                if hadFocus { window?.makeFirstResponder(self) }
            }
            return
        }
        if words?.id != id {
            words?.removeFromSuperview()
            let field = WordsField(id: id, session: session)
            words = field
            addSubview(field)
            field.place(in: self)
            window?.makeFirstResponder(field.text)
            field.text.selectAll(nil)
        } else {
            words?.place(in: self)
        }
    }

    /// Where the words of a mark are typed: the middle of its box and how much a unit takes.
    func place(of m: Mark) -> (middle: CGPoint, scale: CGFloat) { (point(m.center), scale) }

    // MARK: Pointer

    private func keys(_ event: NSEvent) -> Modifiers {
        var k: Modifiers = []
        if event.modifierFlags.contains(.shift) { k.insert(.shift) }
        if event.modifierFlags.contains(.option) { k.insert(.option) }
        if event.modifierFlags.contains(.command) { k.insert(.command) }
        return k
    }

    private func place(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let editor = editor else { return }
        if holdsHand { return startPan(event) }
        editor.press(at: unit(place(event)), keys(event), clicks: event.clickCount)
    }

    override func mouseDragged(with event: NSEvent) {
        if panFrom != nil { return continuePan(event) }
        editor?.drag(to: unit(place(event)), keys(event))
    }

    override func mouseUp(with event: NSEvent) {
        if panFrom != nil { return endPan() }
        editor?.release()
        updateCursor()
    }

    override func otherMouseDown(with event: NSEvent) { startPan(event) }
    override func otherMouseDragged(with event: NSEvent) { continuePan(event) }
    override func otherMouseUp(with event: NSEvent) { endPan() }

    private func startPan(_ event: NSEvent) {
        panFrom = (place(event), imageRect.origin)
        NSCursor.closedHand.set()
    }

    private func continuePan(_ event: NSEvent) {
        guard let from = panFrom else { return }
        let p = place(event)
        pan(CGVector(dx: from.origin.x + p.x - from.pointer.x - imageRect.minX, dy: from.origin.y + p.y - from.pointer.y - imageRect.minY))
    }

    private func endPan() {
        panFrom = nil
        updateCursor()
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let editor = editor else { return nil }
        editor.endTyping()
        let m = editor.topMark(at: unit(place(event)))
        if let m = m, !editor.selection.contains(m.id) { editor.choose([m.id]) }
        return makeMenu?(m)
    }

    // MARK: Cursor

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) { updateCursor() }
    override func cursorUpdate(with event: NSEvent) { updateCursor() }
    override func mouseExited(with event: NSEvent) { NSCursor.arrow.set() }

    private func updateCursor() {
        guard let window = window, let editor = editor else { return }
        let p = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        guard bounds.contains(p), words.map({ !$0.frame.contains(p) }) ?? true else { return }
        cursor(at: p, editor).set()
    }

    private func cursor(at p: CGPoint, _ editor: Editor) -> NSCursor {
        if holdsHand { return panFrom == nil ? .openHand : .closedHand }
        switch editor.spot(at: unit(p)) {
        case .handle(let h): return Cursors.resize(h, angle: editor.handled.map { $0.canTurn ? $0.angle : 0 } ?? 0)
        case .turn: return Cursors.turn
        case .mark(let id): return editor.selection.contains(id) ? Cursors.move : .pointingHand
        case .empty:
            switch editor.tool {
            case .select, .adjust, .image: return .arrow
            case .text: return .iBeam
            default: return .crosshair
            }
        }
    }

    // MARK: Scroll and pinch

    private func readFingers(_ event: NSEvent) { fingers.read(count: event.touches(matching: .touching, in: self).count, at: event.timestamp) }
    override func touchesBegan(with event: NSEvent) { readFingers(event) }
    override func touchesMoved(with event: NSEvent) { readFingers(event) }
    override func touchesEnded(with event: NSEvent) { readFingers(event) }
    override func touchesCancelled(with event: NSEvent) { readFingers(event) }

    override func scrollWheel(with event: NSEvent) {
        let phase = event.phase, momentum = event.momentumPhase, p = place(event)
        let device = devices.device(isTouch: LargeImagePan.isTouch(precise: event.hasPreciseScrollingDeltas, phase: phase, momentum: momentum),
                                    phase: phase, momentum: momentum, hasFingers: fingers.areThere(at: event.timestamp))
        if phase.contains(.began) || phase.contains(.mayBegin) { stroke.begin() }
        var d = CGVector(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY)
        // With Shift macOS gives the turn of a wheel as a sideways one.
        let isSwapped = event.modifierFlags.contains(.shift) && device != .trackpad && abs(d.dx) > abs(d.dy)
        if isSwapped { d = CGVector(dx: d.dy, dy: d.dx) }
        if device != .trackpad { d = AnnotateHost.directed(d, device == .wheel) }
        switch device {
        case .wheel:
            let raw = event.cgEvent?.getDoubleValueField(isSwapped ? .scrollWheelEventRawDeltaAxis2 : .scrollWheelEventRawDeltaAxis1) ?? 0
            let n = clicks.count(deltaY: d.dy, raw: raw, isPrecise: event.hasPreciseScrollingDeltas, at: event.timestamp)
            if n != 0 { zoom(to: ZoomSteps.ratio(after: n, from: ratio, in: range, rests: rests), around: p) }
        case .trackpad where !event.modifierFlags.contains(.command): pan(CGVector(dx: d.dx, dy: -d.dy))
        default: if d.dy != 0 { zoom(to: stroke.move(by: d.dy, from: ratio, in: range, rests: rests), around: p) }
        }
    }

    override func magnify(with event: NSEvent) {
        if event.phase.contains(.began) { pinch.begin() }
        guard event.magnification > -1 else { return }
        zoom(to: pinch.move(logarithm: log(1 + event.magnification), from: ratio, in: range, rests: rests), around: place(event))
    }

    override func smartMagnify(with event: NSEvent) { isFitted ? zoom(to: 1, around: place(event)) : zoomToFit() }

    // MARK: Files

    private func files(_ info: NSDraggingInfo) -> [URL] {
        info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { editor != nil && !files(sender).isEmpty ? .copy : [] }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = files(sender)
        guard !urls.isEmpty else { return false }
        onDrop?(urls)
        return true
    }

    /// For the pictures of the tests: everything that is drawn here, without the screen.
    func render(in context: CGContext) { canvas.layer?.render(in: context) }
}

// MARK: - Layers

/// The layers of the picture, from the lowest.
private final class Canvas: NSView {
    let photo = PhotoLayer(), detail = PhotoLayer(), ghost = CALayer(), sheets = CALayer()
    let guides = CAShapeLayer(), marquee = CAShapeLayer(), frames = CAShapeLayer(), dots = CAShapeLayer()

    init() {
        super.init(frame: .zero)
        layer = CALayer()
        wantsLayer = true
        for l in [photo, detail, ghost, sheets, guides, marquee, frames, dots] as [CALayer] { layer?.addSublayer(l) }
        ghost.opacity = 0.35
        for l in [guides, frames, marquee] { l.fillColor = nil; l.lineWidth = 1 }
        guides.lineWidth = 1.25
        dots.strokeColor = .white
        dots.lineWidth = 1.5
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ list: [Scene.Sheet], place: (CGRect) -> CGRect) {
        var layers = sheets.sublayers ?? []
        while layers.count > list.count { layers.removeLast().removeFromSuperlayer() }
        while layers.count < list.count {
            let l = CALayer()
            sheets.addSublayer(l)
            layers.append(l)
        }
        for (l, s) in zip(layers, list) {
            if (l.contents as AnyObject?) !== s.image { l.contents = s.image }
            l.frame = place(s.rect)
            l.mask = s.outline.map { cut($0, of: s.rect, in: l, was: l.mask as? CAShapeLayer) }
        }
    }

    /// The line a blurred area is seen in, in the points of its layer, whose y goes up.
    private func cut(_ outline: CGPath, of rect: CGRect, in layer: CALayer, was: CAShapeLayer?) -> CAShapeLayer {
        let mask = was ?? CAShapeLayer(), k = layer.bounds.width / rect.width
        var t = CGAffineTransform(a: k, b: 0, c: 0, d: -k, tx: -rect.minX * k, ty: rect.maxY * k)
        let path = outline.copy(using: &t)
        mask.contentsScale = window?.backingScaleFactor ?? 2
        mask.frame = layer.bounds
        if mask.path != path { mask.path = path }
        return mask
    }
}

private final class PhotoLayer: CALayer {
    func show(_ image: CGImage, in rect: CGRect, isSharp: Bool) {
        if (contents as AnyObject?) !== image { contents = image }
        frame = rect
        magnificationFilter = isSharp ? .nearest : .linear
        minificationFilter = .trilinear
    }
}
