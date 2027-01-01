//
//  TransparencyChecker.swift
//  Nami
//
//  The checkerboard behind transparent images, in the large view, in the thumbnails and in the
//  previews, with the tile colors of AIV (Roccobot's image viewer for Android). The tiles are those
//  of the theme as long as they set the drawing off, and otherwise the opposite ones. One view draws
//  them everywhere: a layer with one pixel per tile, scaled up without smoothing, so it costs a small
//  texture at any size and never redraws while the image moves or zooms. TransparencyGroundView adds
//  the thin dashed lines that mark the edges of the image.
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

    var grays: [Double] { [Double(levels.first), Double(levels.second)] }

    static func matching(isDark: Bool) -> CheckerTiles { isDark ? .dark : .light }
    var opposite: CheckerTiles { self == .light ? .dark : .light }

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
/// size on screen, and start at the top left corner of the view.
final class CheckerboardView: NSView {
    private let tileSide: CGFloat
    /// The board is made of squares of `CheckerTiles.patternSide` tiles a side, as many as the
    /// view needs.
    private var squares: [CALayer] = []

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

    /// Moves the board to `frame`, without the animation of a layer.
    func place(_ frame: CGRect) {
        guard frame != self.frame else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.frame = frame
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

        let side = tileSide * CGFloat(CheckerTiles.patternSide)
        let columns = Int((bounds.width / side).rounded(.up)), rows = Int((bounds.height / side).rounded(.up))
        while squares.count < columns * rows {
            let square = CALayer()
            square.magnificationFilter = .nearest
            square.minificationFilter = .nearest
            square.contents = tiles.pattern
            layer.addSublayer(square)
            squares.append(square)
        }
        while squares.count > columns * rows { squares.removeLast().removeFromSuperlayer() }
        for (index, square) in squares.enumerated() {
            square.frame = CGRect(x: CGFloat(index % columns) * side, y: bounds.maxY - CGFloat(index / columns + 1) * side, width: side, height: side)
        }
    }
}

/// Four thin dashed lines along the edges of an image, right outside it, from one side of the view to
/// the other. An edge that is out of the view has no line.
final class EdgeLinesView: NSView {
    private let lines = CAShapeLayer()

    /// The tiles under the lines, which are dark on the light ones and light on the dark ones.
    var tiles: CheckerTiles = .light {
        didSet { if tiles != oldValue { lines.strokeColor = Self.color(on: tiles) } }
    }

    private(set) var image: CGRect?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        lines.fillColor = nil
        lines.lineWidth = 1
        lines.lineDashPattern = [4, 3]
        lines.strokeColor = Self.color(on: tiles)
        layer?.addSublayer(lines)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    private static func color(on tiles: CheckerTiles) -> CGColor {
        tiles == .light ? CGColor(gray: 0, alpha: 0.45) : CGColor(gray: 1, alpha: 0.5)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Draws the lines of an image at `image`, in the coordinates of this view; nil for none.
    func show(_ image: CGRect?) {
        self.image = image
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lines.frame = bounds
        lines.path = image.flatMap { Self.path(around: $0, in: bounds) }
        CATransaction.commit()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        show(image)
    }

    /// The lines half a point outside `image`, so that they cover nothing of it; nil with every
    /// edge out of `view`.
    static func path(around image: CGRect, in view: CGRect) -> CGPath? {
        let path = CGMutablePath(), edges = image.insetBy(dx: -0.5, dy: -0.5)
        for x in [edges.minX, edges.maxX] where x > view.minX && x < view.maxX {
            path.move(to: CGPoint(x: x, y: view.maxY))
            path.addLine(to: CGPoint(x: x, y: view.minY))
        }
        for y in [edges.maxY, edges.minY] where y > view.minY && y < view.maxY {
            path.move(to: CGPoint(x: view.minX, y: y))
            path.addLine(to: CGPoint(x: view.maxX, y: y))
        }
        return path.isEmpty ? nil : path
    }
}

/// What the board lies on: the frosted glass, a solid color or a plain window.
struct TransparencySurface: Equatable {
    /// The theme.
    var isDark: Bool
    /// The gray of the surface, 0-255.
    var level: Double
    /// How much of the board shows, unless the drawing needs more to be told apart.
    var opacity: Double

    /// The frosted glass has the colors of what is behind the window: about these, on a common desktop.
    static func glass(isDark: Bool, opacity: Double) -> TransparencySurface {
        TransparencySurface(isDark: isDark, level: isDark ? 0x2A : 0xE6, opacity: opacity)
    }
}

/// The ground of a view that shows one image: one checkerboard over the whole of it, always of the
/// same strength, and the lines along the edges of the image. It is there only for an image that
/// lets something through.
class TransparencyGroundView: NSView {
    let board = CheckerboardView(tileSide: 12, opacity: 1)
    let lines = EdgeLinesView()

    /// Whether the image lets something through; the ground can be hidden all the same, while the
    /// image has no room.
    private(set) var isWanted = false
    var tiles: CheckerTiles { board.tiles }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [board, lines] {
            view.autoresizingMask = [.width, .height]
            view.frame = bounds
            addSubview(view)
        }
        board.isHidden = false
        isHidden = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    // Clicks and drops belong to the image in front.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The look for an image with `facts`; nil, or an opaque image, for no ground.
    func show(_ facts: TransparencyFacts?, on surface: TransparencySurface) {
        isWanted = facts?.isTransparent == true
        guard isWanted, let facts else { return }
        let look = facts.look(on: surface)
        board.tiles = look.tiles
        lines.tiles = look.tiles
        if board.alphaValue != look.opacity { board.alphaValue = look.opacity }
    }

    /// Follows the image, at `frame` in the coordinates of this view. The tiles stay still and keep
    /// their size while it moves and zooms over them.
    func place(image frame: CGRect) {
        isHidden = !isWanted || frame.width <= 0 || frame.height <= 0
        lines.show(isHidden ? nil : frame)
    }
}

/// What an image shows through its transparent pixels, and which board sets the drawing off.
struct TransparencyFacts {
    let isTransparent: Bool
    /// How much of the drawing has each gray, by its luminance, in equal steps from black to white,
    /// for each alpha from nothing to solid. Together they are 1; empty for an opaque image.
    private let shares: [Float]

    static let opaque = TransparencyFacts(isTransparent: false, shares: [])
    /// An image not read yet that is taken for transparent: it gets the tiles of the theme.
    static let unread = TransparencyFacts(isTransparent: true, shares: [])

    private static let steps = 64
    private static let alphaSteps = 8
    private static let sampleSide = 48
    /// Below this contrast a part of the drawing gets lost in the tiles. It is less than the 3 that
    /// WCAG 2.2 asks for the parts of an interface: no gray reaches it on both pairs of tiles, so no
    /// plain drawing would ever keep those of the theme.
    static let leastContrast = 2.0
    /// Below this alpha a sampled pixel lets the background through. Sampling averages an area,
    /// so the rounded corner of a window still counts.
    private static let opaqueAlpha = 252.0 / 255
    /// The tiles of the theme stay as long as they lose no more than this share of the drawing.
    private static let bearableLoss = 0.25
    /// The opposite tiles have to save at least this much more of it.
    private static let leastGain = 0.1
    /// The strongest board there is, for a drawing that nothing fainter sets off.
    static let strongOpacity = 0.92

    /// Reads a small sample of `image`. `isTransparent` is for an image whose pixels were read one
    /// by one: the sample can miss a hole.
    static func read(_ image: NSImage, isTransparent: Bool? = nil) -> TransparencyFacts {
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
        return read(premultipliedRGBA: pixels, isTransparent: isTransparent)
    }

    private static func read(premultipliedRGBA pixels: [UInt8], isTransparent known: Bool?) -> TransparencyFacts {
        var isTransparent = false
        var total: Float = 0, shares = [Float](repeating: 0, count: steps * (alphaSteps + 1))
        for at in stride(from: 0, to: pixels.count - 3, by: 4) {
            let alpha = Double(pixels[at + 3]) / 255
            if alpha < opaqueAlpha { isTransparent = true }
            guard alpha > 0.05 else { continue }
            func channel(_ offset: Int) -> Double { min(Double(pixels[at + offset]) / 255 / alpha, 1) }
            let gray = Contrast.gray(luminance: Contrast.luminance(red: channel(0), green: channel(1), blue: channel(2)))
            let solid = Int((alpha * Double(alphaSteps)).rounded())
            shares[solid * steps + min(Int(gray / 255 * Double(steps)), steps - 1)] += Float(alpha)
            total += Float(alpha)
        }
        guard known ?? isTransparent else { return .opaque }
        return TransparencyFacts(isTransparent: true, shares: total > 0 ? shares.map { $0 / total } : [])
    }

    /// The share of the drawing that can't be told apart from a board with `grays`: by its own
    /// colors, or with the board that shows through them.
    private func lost(on grays: [Double], seenThrough: Bool = false) -> Double {
        let grounds = grays.map { (gray: $0, luminance: Contrast.luminance(gray: $0)) }
        return shares.enumerated().reduce(0) { sum, share in
            guard share.element > 0 else { return sum }
            let own = (Double(share.offset % Self.steps) + 0.5) * 255 / Double(Self.steps)
            let alpha = seenThrough ? Double(share.offset / Self.steps) / Double(Self.alphaSteps) : 1
            let isLost = grounds.contains { Contrast.ratio(Contrast.luminance(gray: own * alpha + $0.gray * (1 - alpha)), $0.luminance) < Self.leastContrast }
            return isLost ? sum + Double(share.element) : sum
        }
    }

    /// The tiles of the theme, unless they lose a good part of the drawing and the others lose less.
    func tiles(isDark: Bool) -> CheckerTiles {
        let own = CheckerTiles.matching(isDark: isDark), loss = lost(on: own.grays)
        return loss <= Self.bearableLoss || loss <= lost(on: own.opposite.grays) + Self.leastGain ? own : own.opposite
    }

    /// The tiles, and how much of them shows on `surface`: as little as the surface wants, for the
    /// tiles of the theme and for the opposite ones alike, and no more than it takes to set the
    /// drawing off when what shows through the board would lose it.
    func look(on surface: TransparencySurface) -> (tiles: CheckerTiles, opacity: Double) {
        let tiles = tiles(isDark: surface.isDark)
        func loss(at opacity: Double) -> Double {
            lost(on: tiles.grays.map { $0 * opacity + surface.level * (1 - opacity) }, seenThrough: true)
        }
        let bearable = max(Self.bearableLoss, loss(at: Self.strongOpacity) + Self.leastGain)
        let percents = stride(from: Int((surface.opacity * 100).rounded()), to: Int(Self.strongOpacity * 100), by: 2)
        let enough = percents.lazy.map { Double($0) / 100 }.first { loss(at: $0) <= bearable }
        return (tiles, enough ?? Self.strongOpacity)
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
    /// `scanSide` on the longest side: not for the main thread. `margin` pixels on each side don't
    /// count: the edge of a vector drawing can be blended with nothing.
    static func hasTransparentPixel(_ image: CGImage, margin: Int = 0) -> Bool {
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
        guard width > 2 * margin, height > 2 * margin else { return false }
        for row in margin..<(height - margin) {
            let line = UnsafeBufferPointer(start: pixels + row * context.bytesPerRow + margin, count: width - 2 * margin)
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

    /// The gray, 0-255, with this luminance.
    static func gray(luminance: Double) -> Double {
        255 * (luminance <= 0.0031308 ? luminance * 12.92 : 1.055 * pow(luminance, 1 / 2.4) - 0.055)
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
            let facts = isTransparent ? TransparencyFacts.read(NSImage(cgImage: pixels, size: .zero), isTransparent: true) : .opaque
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
