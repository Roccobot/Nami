//
//  TransparencyChecker.swift
//  Nami
//
//  The checkerboard behind transparent images, in the thumbnails and in the large view, with the
//  tile colors of AIV (Roccobot's image viewer for Android) and the same choice between the light
//  and the dark tiles. One view draws it in both places:
//  a layer with one pixel per tile, scaled up without smoothing, so it costs a small texture at
//  any size and never redraws while the image moves or zooms. Also the dashed outline of the
//  artboard of a vector file, which Nami does not show now.
//  No app types, so Tests/run_viewer_checks.py compiles it alone.
//

import Cocoa

/// The two pairs of tiles, as AIV has them for its light and its dark theme.
enum CheckerTiles {
    case light, dark

    /// Gray levels, 0-255: the tile of the top left corner, and the other one.
    var levels: (first: Int, second: Int) {
        switch self {
        case .light: return (0xDD, 0xEE)
        case .dark: return (0x33, 0x22)
        }
    }

    /// A square of 64 x 64 tiles, one pixel each.
    var pattern: CGImage { self == .light ? Self.lightPattern : Self.darkPattern }

    static let patternSide = 64
    private static let lightPattern = makePattern(.light)
    private static let darkPattern = makePattern(.dark)

    private static func makePattern(_ tiles: CheckerTiles) -> CGImage {
        let side = patternSide
        var bytes = [UInt8](repeating: 255, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let level = UInt8((x + y) % 2 == 0 ? tiles.levels.first : tiles.levels.second)
                for channel in 0..<3 { bytes[(y * side + x) * 4 + channel] = level }
            }
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }
}

/// The checkerboard as a view, for the place right behind an image view. The tiles have a fixed
/// size on screen.
final class CheckerboardView: NSView {
    private let tileSide: CGFloat
    /// The board is made of squares of `CheckerTiles.patternSide` tiles a side, as many as the
    /// view needs.
    private var squares: [CALayer] = []
    /// Where the first tile starts, in the coordinates of this view; nil for the top left corner.
    private var anchor: CGPoint?

    /// Set by the owner when its image can be seen through; the view does not look at the image.
    var isWanted = false

    init(tileSide: CGFloat, opacity: CGFloat) {
        self.tileSide = tileSide
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = true
        layer?.masksToBounds = true
        alphaValue = opacity
        isHidden = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    var tiles: CheckerTiles = .light {
        didSet {
            guard tiles != oldValue else { return }
            for square in squares { square.contents = tiles.pattern }
        }
    }

    var cornerRadius: CGFloat = 0 {
        didSet { if cornerRadius != oldValue { layer?.cornerRadius = cornerRadius } }
    }

    // Clicks and drops belong to the image in front.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Moves the board to `frame`, with the first tile at `anchor`, in one step.
    func place(_ frame: CGRect, anchor: CGPoint?) {
        guard frame != self.frame || anchor != self.anchor else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.anchor = anchor
        let isResized = frame.size != self.frame.size
        self.frame = frame
        if !isResized { arrange() }
        CATransaction.commit()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        arrange()
    }

    private func arrange() {
        guard let layer, bounds.width > 0, bounds.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let start = anchor ?? CGPoint(x: 0, y: bounds.maxY)
        let side = tileSide * CGFloat(CheckerTiles.patternSide)
        // The squares that touch the view, counted from the anchor rightwards and downwards
        let columns = Int(((bounds.minX - start.x) / side).rounded(.down))...Int(((bounds.maxX - start.x) / side).rounded(.down))
        let rows = Int(((start.y - bounds.maxY) / side).rounded(.down))...Int(((start.y - bounds.minY) / side).rounded(.down))
        while squares.count < columns.count * rows.count {
            let square = CALayer()
            square.magnificationFilter = .nearest
            square.minificationFilter = .nearest
            square.contents = tiles.pattern
            layer.addSublayer(square)
            squares.append(square)
        }
        while squares.count > columns.count * rows.count { squares.removeLast().removeFromSuperlayer() }
        var index = 0
        for row in rows {
            for column in columns {
                squares[index].frame = CGRect(x: start.x + CGFloat(column) * side, y: start.y - CGFloat(row + 1) * side,
                                              width: side, height: side)
                index += 1
            }
        }
    }
}

/// The dashed outline of the artboard of a vector file, one point outside it so that it covers
/// nothing of the drawing. It fills the large view and draws only the part of the outline near it.
final class ArtboardOutlineView: NSView {
    /// Whether artboards have their outline: true brings it back in the large view and in the
    /// preview of the Finder. A variable for the checks alone.
    static var isInUse = false

    private let outline = CAShapeLayer()
    /// Farther than this from the view the outline is cut: a zoomed artboard is many times the
    /// screen, and a shape that large is not worth drawing.
    private static let reach: CGFloat = 64
    static let cornerRadius: CGFloat = 4

    /// The tiles of the board the outline lies on: it is dark on the light ones and light on the dark ones.
    var tiles: CheckerTiles = .light {
        didSet { outline.strokeColor = Self.color(on: tiles) }
    }

    private(set) var artboard: CGRect?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        outline.fillColor = nil
        outline.lineWidth = 1
        outline.lineDashPattern = [5, 4]
        outline.strokeColor = Self.color(on: tiles)
        layer?.addSublayer(outline)
        isHidden = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    private static func color(on tiles: CheckerTiles) -> CGColor {
        tiles == .light ? CGColor(gray: 0, alpha: 0.45) : CGColor(gray: 1, alpha: 0.55)
    }

    // Clicks and drops belong to the image in front.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Draws the outline around `artboard`, in the coordinates of this view; nil hides it.
    func show(_ artboard: CGRect?) {
        self.artboard = artboard
        guard Self.isInUse, let artboard, let path = Self.path(around: artboard, in: bounds) else {
            isHidden = true
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outline.frame = bounds
        outline.path = path
        CATransaction.commit()
        isHidden = false
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if !isHidden { show(artboard) }
    }

    /// The outline half a point outside `artboard`, cut where it is far from `view`; nil when
    /// nothing of it is near the view.
    static func path(around artboard: CGRect, in view: CGRect) -> CGPath? {
        let rect = artboard.insetBy(dx: -0.5, dy: -0.5).intersection(view.insetBy(dx: -reach, dy: -reach))
        guard !rect.isNull, rect.width >= 2, rect.height >= 2 else { return nil }
        let radius = min(cornerRadius, rect.width / 2, rect.height / 2)
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }
}

/// What a thumbnail shows through its transparent pixels, and which tiles set the drawing off.
struct TransparencyFacts {
    let isTransparent: Bool
    let tiles: CheckerTiles

    static let opaque = TransparencyFacts(isTransparent: false, tiles: .light)

    private static let sampleSide = 48
    /// WCAG 2.2, success criterion 1.4.11: the least contrast for a shape to be told apart.
    static let leastContrast = 3.0
    /// Below this alpha a sampled pixel lets the background through. Sampling averages an area,
    /// so the rounded corner of a window still counts.
    private static let opaqueAlpha = 252.0 / 255

    /// Reads a small sample of `image`. The light tiles are the rule, in both themes: they set
    /// off black and dark drawings, the common ones. The dark tiles take over when more of the
    /// drawing would be lost on the light ones.
    static func read(_ image: NSImage) -> TransparencyFacts {
        guard mayHaveTransparency(image), image.size.width > 0, image.size.height > 0 else { return .opaque }
        let side = sampleSide
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            image.draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        guard drawn else { return .opaque }
        return read(premultipliedRGBA: pixels)
    }

    static func read(premultipliedRGBA pixels: [UInt8]) -> TransparencyFacts {
        var isTransparent = false
        var total = 0.0, lostOnLight = 0.0, lostOnDark = 0.0
        for at in stride(from: 0, to: pixels.count - 3, by: 4) {
            let alpha = Double(pixels[at + 3]) / 255
            if alpha < opaqueAlpha { isTransparent = true }
            guard alpha > 0.05 else { continue }
            func channel(_ offset: Int) -> Double { min(Double(pixels[at + offset]) / 255 / alpha, 1) }
            let luminance = Contrast.luminance(red: channel(0), green: channel(1), blue: channel(2))
            total += alpha
            if Contrast.least(luminance, on: .light) < leastContrast { lostOnLight += alpha }
            if Contrast.least(luminance, on: .dark) < leastContrast { lostOnDark += alpha }
        }
        guard isTransparent else { return .opaque }
        // A tenth of the drawing apart, so a few pixels do not flip the board
        return TransparencyFacts(isTransparent: true, tiles: total > 0 && lostOnLight > lostOnDark + total / 10 ? .dark : .light)
    }

    /// Whether the image can have transparent pixels, from its representations alone: vector
    /// drawings always can, bitmaps when they have an alpha channel.
    static func mayHaveTransparency(_ image: NSImage) -> Bool {
        image.representations.contains { rep in
            if let bitmap = rep as? NSBitmapImageRep { return bitmap.hasAlpha }
            // A vector drawing has no pixels of its own
            if rep.pixelsWide == 0 || rep.pixelsHigh == 0 { return true }
            return rep.hasAlpha
        }
    }
}

extension TransparencyFacts {
    /// Whether some pixel of the image lets the background through, however few they are: the
    /// sample misses a small hole or the thin edge of a rounded corner. It reads every pixel, up to
    /// `scanSide` on the longest side: not for the main thread.
    static func hasTransparentPixel(_ image: CGImage) -> Bool {
        guard ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) else { return false }
        let shrink = min(1, Double(scanSide) / Double(max(image.width, image.height, 1)))
        let width = max(1, Int(Double(image.width) * shrink)), height = max(1, Int(Double(image.height) * shrink))
        // One byte for each pixel, its alpha
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
        context.interpolationQuality = shrink < 1 ? .medium : .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        let opaque = UInt8(opaqueAlpha * 255)
        for row in 0..<height {
            let line = UnsafeBufferPointer(start: pixels + row * context.bytesPerRow, count: width)
            if line.contains(where: { $0 < opaque }) { return true }
        }
        return false
    }

    private static let scanSide = 8192
}

/// Contrast as WCAG 2.2 measures it.
enum Contrast {
    static func luminance(red: Double, green: Double, blue: Double) -> Double {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    static func luminance(gray level: Double) -> Double {
        luminance(red: level / 255, green: level / 255, blue: level / 255)
    }

    static func ratio(_ a: Double, _ b: Double) -> Double {
        (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The contrast of a drawing against the tile closer to it.
    static func least(_ drawing: Double, on tiles: CheckerTiles) -> Double {
        let (first, second) = tiles.levels
        return min(ratio(drawing, luminance(gray: Double(first))), ratio(drawing, luminance(gray: Double(second))))
    }
}

private var transparencyFactsKey: UInt8 = 0
private var transparentPixelKey: UInt8 = 0

extension NSImage {
    /// Read once per image and kept with it: the thread that makes the thumbnails reads it, so
    /// the grid finds it ready.
    var transparencyFacts: TransparencyFacts {
        if let box = objc_getAssociatedObject(self, &transparencyFactsKey) as? Box { return box.facts }
        let facts = TransparencyFacts.read(self)
        objc_setAssociatedObject(self, &transparencyFactsKey, Box(facts), .OBJC_ASSOCIATION_RETAIN)
        return facts
    }

    /// What `readTransparentPixel` found, nil before it.
    var hasTransparentPixel: Bool? { (objc_getAssociatedObject(self, &transparentPixelKey) as? NSNumber)?.boolValue }

    /// Looks at the pixels of the image, away from the main thread, and answers on it. The image
    /// keeps the answer, so it is read once.
    func readTransparentPixel(_ done: @escaping () -> Void) {
        guard let pixels = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let isTransparent = TransparencyFacts.hasTransparentPixel(pixels)
            let facts = isTransparent ? TransparencyFacts.read(NSImage(cgImage: pixels, size: .zero)) : .opaque
            DispatchQueue.main.async {
                objc_setAssociatedObject(self, &transparencyFactsKey, Box(facts), .OBJC_ASSOCIATION_RETAIN)
                objc_setAssociatedObject(self, &transparentPixelKey, NSNumber(value: isTransparent), .OBJC_ASSOCIATION_RETAIN)
                done()
            }
        }
    }

    private final class Box {
        let facts: TransparencyFacts
        init(_ facts: TransparencyFacts) { self.facts = facts }
    }
}
