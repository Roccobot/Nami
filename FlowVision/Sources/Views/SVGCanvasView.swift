//
//  SVGCanvasView.swift
//  Nami
//
//  The large view of a vector file: an SVG, or one artboard of an Illustrator file. It lies inside the image view and fills it:
//  zooming and moving only scale layers that already have their pixels, at the rate of the
//  display, and the part of the drawing on screen is drawn again, in the background, at its exact
//  size once the zoom stops.
//

import Cocoa

final class SVGCanvasView: NSView {
    /// False while the image view shows something else.
    private(set) var isActive = false

    /// The name of the artboard, read after the drawing is on its way; nil when the file has none.
    private(set) var artboardName: String?
    /// Called when there is something new to know of the file on show: its artboards, their name, or
    /// its first drawing.
    var onContentChange: (() -> Void)?

    private var url: URL?
    /// The artboard on show, from 0.
    private(set) var artboard = 0
    /// How many the file has; 1 until it is read.
    var artboardCount: Int { document?.artboardCount ?? 1 }
    /// Tells this version of the file and this artboard from any other; nil until the file is read.
    var documentKey: String? { document?.key }
    private var document: SVGDocument? { didSet { holdDocument() } }
    /// The document that keeps its copies for this view: none while the large view is closed.
    private var held: SVGDocument? {
        didSet {
            guard held !== oldValue else { return }
            oldValue?.endShowing()
            held?.beginShowing()
        }
    }
    /// Quarter turns clockwise, 0 to 3, then the mirroring: both are only a transform of the layers.
    private var quarterTurns = 0
    private var isMirrored = false

    /// The whole drawing, and the visible part at the size on screen when the whole is too large.
    private(set) var base: SVGBitmap? {
        didSet { if oldValue == nil && base != nil { onContentChange?() } }
    }
    private var detail: SVGBitmap?

    /// Everything in the coordinates of the file, turned and mirrored as one.
    private let content = CALayer()
    /// The base, in four pieces around the detail: a transparent drawing must not show through
    /// from under its own sharp copy.
    private let pieces = (0..<4).map { _ in CALayer() }
    private let detailLayer = CALayer()

    /// The file being read, before there is a document to draw.
    private var reading: SVGRenderTask?
    /// One drawing at a time; `needsAnother` asks for a new one as soon as it ends.
    private var task: SVGRenderTask?
    private var needsAnother = false
    /// Drawings asked again after one that gave nothing.
    private var retries = 0
    private var settling: DispatchWorkItem?
    /// Grows at every new file, so late answers about the previous one are recognized.
    private var generation = 0
    private var lastSize = CGSize.zero

    /// The zoom counts as stopped after this time without a new size.
    private static let settleDelay: TimeInterval = 0.07
    /// Up to this many pixels the whole drawing is made at its exact size, and moving it around
    /// never uncovers a blurred part.
    private static let wholePixels = 6_000_000
    /// Extra space drawn around the visible part, as a share of it, to move without waiting.
    private static let margin = 0.12
    /// With nothing to show, AppKit's drawing takes the place of a slower one after this time.
    private static let draftDelay: TimeInterval = 0.25
    private static let draftLength = 1024.0
    /// How many seconds to wait for a file that keeps AppKit busy.
    private static let longestWait = 60

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        for piece in pieces + [detailLayer] {
            piece.contentsGravity = .resize
            piece.minificationFilter = .trilinear
            content.addSublayer(piece)
        }
        layer?.addSublayer(content)
        autoresizingMask = [.width, .height]
        isHidden = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    deinit { held?.endShowing() }

    // Clicks, drags and drops belong to the image view.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: Content

    /// Shows an artboard of the file at `url`: at once if it was drawn before, else `placeholder` (its
    /// thumbnail) until the drawing is ready.
    func show(_ url: URL, artboard: Int = 0, quarterTurns: Int, isMirrored: Bool, placeholder: NSImage?, isReloading: Bool) {
        cancelWork()
        isActive = true
        isHidden = false
        self.url = url
        self.artboard = artboard
        self.quarterTurns = ((quarterTurns % 4) + 4) % 4
        self.isMirrored = isMirrored
        document = nil
        artboardName = nil
        base = nil
        detail = nil
        detailLayer.contents = nil
        lastSize = bounds.size
        setPieces(placeholder)
        arrange()
        read(url, isEmpty: placeholder == nil, isReloading: isReloading)
    }

    /// Reads the file, away from the main thread unless it is already in memory, and draws it.
    /// `isEmpty` is true with nothing on screen in the meantime.
    private func read(_ url: URL, isEmpty: Bool, isReloading: Bool = false) {
        let artboard = artboard
        if let document = SVGDocument.cached(url, artboard: artboard) {
            begin(document, isEmpty: isEmpty, isReloading: isReloading)
            return
        }
        let reading = SVGRenderTask()
        self.reading = reading
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            // With an arrow key held down the file may be gone before its turn comes
            guard !reading.isCancelled else { return }
            let document = SVGDocument.load(url, artboard: artboard)
            DispatchQueue.main.async {
                guard let self, self.reading === reading, let document else { return }
                self.reading = nil
                self.begin(document, isEmpty: isEmpty, isReloading: isReloading)
            }
        }
    }

    private func begin(_ document: SVGDocument, isEmpty: Bool, isReloading: Bool) {
        self.document = document
        if document.artboardCount > 1 { onContentChange?() }
        if isReloading {
            SVGRenderer.forgetBase(of: document)
            SVGTextRenderer.forgetDelays(of: document)
        } else if let ready = SVGRenderer.base(of: document) {
            base = ready
            setPieces(ready.surface)
            arrange()
        }
        settle()
        if base == nil && isEmpty && document.engine == .webKit { scheduleDraft(document) }
        readArtboardName(of: document)
    }

    private func readArtboardName(of document: SVGDocument) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let name = document.artboardName else { return }
            DispatchQueue.main.async {
                guard let self, self.document === document else { return }
                self.artboardName = name
                self.onContentChange?()
            }
        }
    }

    /// Leaves the image view to another image.
    func clear() {
        guard isActive else { return }
        cancelWork()
        isActive = false
        isHidden = true
        url = nil
        document = nil
        artboardName = nil
        base = nil
        detail = nil
        setPieces(nil)
        detailLayer.contents = nil
    }

    func setMirrored(_ isMirrored: Bool) {
        self.isMirrored = isMirrored
        arrange()
        // The other side of a zoomed drawing is on screen now
        if base != nil && settling == nil { settle() }
    }

    /// The file as an image, for the code that asks the image view for one (editing, text
    /// recognition): drawn only when somebody uses it.
    var image: NSImage? {
        guard let url else { return nil }
        let turned = quarterTurns % 2 == 1
        let size = document?.size ?? bounds.size
        let (turns, mirrored, base, document, artboard) = (quarterTurns, isMirrored, base, document, artboard)
        return NSImage(size: turned ? NSSize(width: size.height, height: size.width) : size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let side = turned ? CGSize(width: rect.height, height: rect.width) : rect.size
            context.translateBy(x: rect.midX, y: rect.midY)
            context.concatenate(Self.transform(quarterTurns: turns, isMirrored: mirrored))
            let target = CGRect(x: -side.width / 2, y: -side.height / 2, width: side.width, height: side.height)
            if let document, document.engine == .appKit {
                return document.withRepresentation { $0.draw(in: target) } ?? false
            }
            guard let image = base?.makeImage() ?? SVGRenderer.image(of: url, artboard: artboard)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: target)
            return true
        }
    }

    private func setPieces(_ contents: Any?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for piece in pieces { piece.contents = contents }
        CATransaction.commit()
    }

    private func scheduleDraft(_ document: SVGDocument) {
        let generation = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.draftDelay) { [weak self] in
            guard let self, self.generation == generation, self.base == nil else { return }
            DispatchQueue.global(qos: .userInteractive).async { [weak self] in
                let draft = SVGRenderer.draw(document, SVGRegion(fitting: document.size, length: Self.draftLength), isParallel: false)
                DispatchQueue.main.async {
                    guard let self, self.generation == generation, self.base == nil, let draft else { return }
                    self.setPieces(draft.surface)
                }
            }
        }
    }

    // MARK: Geometry

    /// The transform of a drawing turned clockwise and then mirrored, with the y axis upwards.
    private static func transform(quarterTurns: Int, isMirrored: Bool) -> CGAffineTransform {
        let turned: CGAffineTransform
        switch quarterTurns {
        case 1: turned = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 0)
        case 2: turned = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 0, ty: 0)
        case 3: turned = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 0, ty: 0)
        default: turned = .identity
        }
        return isMirrored ? turned.concatenating(CGAffineTransform(scaleX: -1, y: 1)) : turned
    }

    /// Puts the layers where the size of the view wants them; the pixels stay the same.
    private func arrange() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let size = quarterTurns % 2 == 1 ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        content.bounds = CGRect(origin: .zero, size: size)
        content.position = CGPoint(x: bounds.midX, y: bounds.midY)
        content.setAffineTransform(Self.transform(quarterTurns: quarterTurns, isMirrored: isMirrored))

        let hole = detail?.region.unit ?? .zero
        let around: [CGRect] = detail == nil ? [CGRect(x: 0, y: 0, width: 1, height: 1), .zero, .zero, .zero] : [
            CGRect(x: 0, y: 0, width: 1, height: hole.minY),
            CGRect(x: 0, y: hole.maxY, width: 1, height: 1 - hole.maxY),
            CGRect(x: 0, y: hole.minY, width: hole.minX, height: hole.height),
            CGRect(x: hole.maxX, y: hole.minY, width: 1 - hole.maxX, height: hole.height),
        ]
        for (piece, unit) in zip(pieces, around) {
            piece.isHidden = unit.width <= 0 || unit.height <= 0
            if !piece.isHidden { place(piece, unit, in: size) }
        }
        detailLayer.isHidden = detail == nil
        if detail != nil {
            detailLayer.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
            detailLayer.frame = Self.frame(hole, in: size)
        }
    }

    private func place(_ piece: CALayer, _ unit: CGRect, in size: CGSize) {
        piece.contentsRect = Self.frame(unit, in: CGSize(width: 1, height: 1))
        piece.frame = Self.frame(unit, in: size)
    }

    /// A share of the drawing counted from its top left corner, with the y axis upwards.
    private static func frame(_ unit: CGRect, in size: CGSize) -> CGRect {
        CGRect(x: unit.minX * size.width, y: (1 - unit.maxY) * size.height, width: unit.width * size.width, height: unit.height * size.height)
    }

    /// The image view moved or changed size: follow it at once, and draw again what is missing.
    func imageViewDidMove() {
        guard isActive else { return }
        if bounds.size != lastSize {
            lastSize = bounds.size
            arrange()
            settling?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.settling = nil
                self?.settle()
            }
            settling = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay, execute: work)
        } else if settling == nil && task == nil {
            settle()
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if isActive { settle() }
    }

    private func holdDocument() { held = isHiddenOrHasHiddenAncestor ? nil : document }

    override func viewDidHide() {
        super.viewDidHide()
        holdDocument()
        guard isActive else { return }
        // The large view was closed: keep only the whole drawing
        cancelWork()
        detail = nil
        detailLayer.contents = nil
        arrange()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        holdDocument()
        guard isActive, task == nil else { return }
        if document != nil {
            settle()
        } else if let url, reading == nil {
            // Closed before the file was read
            read(url, isEmpty: true)
        }
    }

    // MARK: Drawing

    private func cancelWork() {
        generation += 1
        reading?.cancel()
        reading = nil
        task?.cancel()
        task = nil
        needsAnother = false
        retries = 0
        settling?.cancel()
        settling = nil
    }

    /// The whole drawing at the size on screen, in pixels.
    private var wantedWhole: SVGRegion {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        let (width, height) = (bounds.width * scale, bounds.height * scale)
        return quarterTurns % 2 == 1 ? SVGRegion(wholeWidth: height, height: width) : SVGRegion(wholeWidth: width, height: height)
    }

    /// The part of `whole` on screen, with `margin` more on every side; nil if it is all outside.
    private func visiblePart(of whole: SVGRegion, margin: Double) -> SVGRegion? {
        guard let imageView = superview, let clip = imageView.superview, bounds.width > 0, bounds.height > 0 else { return nil }
        let visible = imageView.convert(clip.bounds, from: clip).intersection(bounds)
        guard !visible.isNull, visible.width > 0, visible.height > 0 else { return nil }
        // From the view to the drawing: from the center, undoing the mirroring and the turns
        let size = content.bounds.size
        let inFile = visible.offsetBy(dx: -bounds.midX, dy: -bounds.midY)
            .applying(Self.transform(quarterTurns: quarterTurns, isMirrored: isMirrored).inverted())
            .insetBy(dx: -margin * visible.width, dy: -margin * visible.height)
        let (width, height) = (Double(whole.fullWidth), Double(whole.fullHeight))
        func pixel(_ share: Double, _ side: Double, _ rule: FloatingPointRoundingRule) -> Int {
            // A hair is taken off so that an edge right on a pixel does not ask for the next one
            let slack = rule == .down ? 0.01 : -0.01
            return Int(min(max((share * side + slack).rounded(rule), 0), side))
        }
        let left = pixel(inFile.minX / size.width + 0.5, width, .down), right = pixel(inFile.maxX / size.width + 0.5, width, .up)
        let top = pixel(0.5 - inFile.maxY / size.height, height, .down), bottom = pixel(0.5 - inFile.minY / size.height, height, .up)
        guard right > left, bottom > top else { return nil }
        return SVGRegion(fullWidth: whole.fullWidth, fullHeight: whole.fullHeight, x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Draws again, in the background, what is not sharp at the current zoom and position.
    private func settle() {
        // Nothing is drawn for a large view that is closed: opening it again comes back here
        guard isActive, !isHiddenOrHasHiddenAncestor, let document else { return }
        let whole = wantedWhole
        guard base != nil else {
            // The first image: the whole drawing, not larger than what is quick to make
            let longest = Double(max(whole.fullWidth, whole.fullHeight))
            draw(longest > SVGRenderer.baseLength ? SVGRegion(fitting: document.size, length: SVGRenderer.baseLength) : whole, of: document)
            return
        }
        if base?.region == whole {
            if detail != nil {
                detail = nil
                detailLayer.contents = nil
                arrange()
            }
            return
        }
        guard let visible = visiblePart(of: whole, margin: 0) else { return }
        if let detail, detail.region.contains(visible) { return }
        if whole.pixels <= Self.wholePixels && max(whole.width, whole.height) <= SVGBitmap.longestSide {
            draw(whole, of: document)
        } else if let part = visiblePart(of: whole, margin: Self.margin) {
            draw(part, of: document)
        }
    }

    private func draw(_ region: SVGRegion, of document: SVGDocument) {
        if let task {
            needsAnother = true
            task.cancel()
            return
        }
        let generation = generation
        task = SVGRenderer.render(document, region, priority: .large) { [weak self] bitmap in
            guard let self, self.generation == generation else { return }
            self.task = nil
            if let bitmap {
                self.retries = 0
                self.adopt(bitmap, of: document)
            }
            // Moved or zoomed in the meantime, or the first image was smaller than the view
            if self.needsAnother || bitmap != nil {
                self.needsAnother = false
                if self.settling == nil { self.settle() }
            } else {
                self.retry(document)
            }
        }
    }

    /// A drawing gave nothing, often because an older one of the same file is still busy: looks
    /// for what that one leaves, or asks again, once a second.
    private func retry(_ document: SVGDocument) {
        guard retries < (document.isBusy ? Self.longestWait : 2) else { return }
        retries += 1
        let generation = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.generation == generation, self.task == nil else { return }
            if self.base == nil, let ready = SVGRenderer.base(of: document) { self.adopt(ready, of: document) }
            self.settle()
        }
    }

    private func adopt(_ bitmap: SVGBitmap, of document: SVGDocument) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if bitmap.region.isWhole {
            base = bitmap
            SVGRenderer.keepBase(bitmap, of: document)
            setPieces(bitmap.surface)
            detail = nil
            detailLayer.contents = nil
        } else {
            detail = bitmap
            detailLayer.contents = bitmap.surface
        }
        arrange()
    }
}
