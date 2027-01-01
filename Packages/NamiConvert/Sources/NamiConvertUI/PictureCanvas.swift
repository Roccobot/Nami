import AppKit

/// A picture with its smaller copies, each half the one before. The graphics processor then always
/// starts from a copy close to the size on the screen.
struct PictureLevels {
    /// The picture, then its copies.
    private(set) var images: [CGImage]

    /// The picture with its copies, up to the first one no larger than `side`. The copies have the
    /// colors of a screen.
    init(_ image: CGImage, side: Int, screen: CGColorSpace?) {
        images = [image]
        while let last = images.last, max(last.width, last.height) > side {
            guard let half = Self.drawn(last, width: max(1, (last.width + 1) / 2), height: max(1, (last.height + 1) / 2), screen: screen) else { return }
            images.append(half)
        }
    }

    init(made images: [CGImage]) { self.images = images }

    /// The smallest copy with a pixel for each pixel of the screen, for a picture this wide there.
    func level(shownWidth: CGFloat) -> Int { images.lastIndex { CGFloat($0.width) >= shownWidth * 0.999 } ?? 0 }

    /// A copy of a picture, or of a part of it, in the colors of a screen.
    static func drawn(_ image: CGImage, width: Int, height: Int, screen: CGColorSpace?) -> CGImage? {
        guard let context = context(for: image, width: width, height: height, screen: screen) else { return nil }
        context.interpolationQuality = width == image.width && height == image.height ? .none : .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    /// A drawing in the colors of a screen and in the order of its bytes: macOS takes it as it is, while
    /// it would convert anything else on the main thread. It is clear where nothing is drawn, unless
    /// the picture is opaque and fills it.
    static func context(for image: CGImage, width: Int, height: Int, screen: CGColorSpace?, isFilled: Bool = true) -> CGContext? {
        let isOpaque = isFilled && [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let info = (isOpaque ? CGImageAlphaInfo.noneSkipFirst : .premultipliedFirst).rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let known = [screen, image.colorSpace].compactMap { $0 }.first { $0.model == .rgb && $0.supportsOutput }
        guard let space = known ?? CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info)
    }
}

/// Shows a picture at any size and place. The graphics processor scales a copy of the whole picture,
/// with over it the tiles of a finer copy where the picture is large: they are made away from the
/// main thread, so that a movement never waits for them. At rest the part in sight is drawn once at the
/// pixels of the screen.
final class PictureCanvas: NSView {
    /// How a picture is placed.
    struct Place: Equatable {
        /// The whole picture, in the coordinates of the canvas: the origin is at the bottom left.
        var frame = CGRect.zero
        /// Pixels of the screen in a point.
        var backing: CGFloat = 2
        /// The pixels are shown as they are, without blending each with the next.
        var showsPixels = false
        /// A pixel of the picture is a pixel of the screen.
        var isActualSize = false
    }

    /// The tiles of a copy of a picture.
    private struct Sheet: Hashable {
        let picture: Int
        let level: Int
    }

    private struct TileID: Hashable {
        let sheet: Sheet
        let column: Int
        let row: Int
    }

    private struct Made {
        let id: TileID
        let image: CGImage
        /// Its part of the picture, from 0 to 1 from the top left.
        let share: CGRect
    }

    /// How long a picture is still before the part in sight is drawn at its best.
    static let rest: TimeInterval = 0.12
    /// The longest side of the copy that is always whole on the graphics processor.
    static let wholeSide = 2_048
    /// The side of a tile, in pixels of its copy.
    private static let tileSide = 512

    private var original: CGImage?
    /// The colors the copies are made in.
    private var screen: CGColorSpace?
    private var levels: PictureLevels?
    private var place = Place()
    /// Counts the pictures: what is made for one of them is of no use to the next.
    private var picture = 0
    /// The picture that the copies in use are of.
    private var sheetPicture = 0
    private let root = CALayer(), base = CALayer(), tiled = CALayer(), still = CALayer()
    /// The tiles there are, each with its part of the picture, from 0 to 1 from the top left.
    private var tiles: [TileID: (layer: CALayer, share: CGRect)] = [:]
    private var making: [TileID: Operation] = [:]
    /// The tiles that are ready and not on show yet.
    private var made: [Made] = []
    /// The tiles on show: those of a new sheet take their place all together.
    private var front: Sheet?
    private var timer: Timer?
    private let copies = DispatchQueue(label: "NamiConvert.canvas", qos: .userInitiated)
    private let tileQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "NamiConvert.tiles"
        queue.maxConcurrentOperationCount = 4
        queue.qualityOfService = .userInteractive
        return queue
    }()

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = root
        wantsLayer = true
        // The view tells its layer to clip: the value written on the layer alone is replaced by the view's.
        clipsToBounds = true
        for layer in [base, tiled, still] { root.addSublayer(layer) }
        for layer in [base, still] {
            layer.contentsGravity = .resize
            layer.isHidden = true
        }
        // A copy shown much smaller is first averaged, as a good reduction is.
        base.minificationFilter = .trilinear
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        timer?.invalidate()
        tileQueue.cancelAllOperations()
    }

    /// The clicks go to the view that moves the picture.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Another picture. With `keepsLast`, for a picture of the same size in place of the last, what is on
    /// show stays until the new one is ready.
    func show(_ image: CGImage, at place: Place, keepsLast: Bool) {
        self.place = place
        original = image
        screen = window?.screen?.colorSpace?.cgColorSpace
        picture += 1
        if !keepsLast {
            front = nil
            removeTiles { _ in true }
        }
        if !keepsLast || levels == nil { use([image], whole: image) }
        settle()
        let asked = picture, screen = self.screen
        copies.async { [weak self] in
            let images = PictureLevels(image, side: Self.wholeSide, screen: screen).images
            guard let last = images.last, let whole = images.count > 1 ? last : PictureLevels.drawn(last, width: last.width, height: last.height, screen: screen) else { return }
            DispatchQueue.main.async {
                guard let self = self, self.picture == asked else { return }
                self.use(images, whole: whole)
                self.settle()
            }
        }
    }

    private func use(_ images: [CGImage], whole: CGImage) {
        levels = PictureLevels(made: images)
        withoutAnimation { base.contents = whole }
        sheetPicture = picture
    }

    /// The copies are in the colors of a screen: on another one they are made again.
    private func followScreen() {
        guard let image = original, let space = window?.screen?.colorSpace?.cgColorSpace, space != screen else { return }
        show(image, at: place, keepsLast: true)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        followScreen()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        followScreen()
    }

    func move(to place: Place) {
        guard place != self.place else { return }
        self.place = place
        settle()
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        settle()
    }

    private func withoutAnimation(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }

    /// The picture in the coordinates of the canvas. At its real size it is on the grid of the screen,
    /// where every pixel stays sharp.
    private var frameOnGrid: CGRect {
        var frame = place.frame
        if place.isActualSize {
            frame.origin = CGPoint(x: (frame.minX * place.backing).rounded() / place.backing, y: (frame.minY * place.backing).rounded() / place.backing)
        }
        return frame
    }

    /// Puts everything where the picture is, and asks for the tiles that are missing.
    private func settle() {
        withoutAnimation {
            still.isHidden = true
            timer?.invalidate()
            let frame = frameOnGrid, seen = frame.intersection(bounds)
            guard let levels = levels, !seen.isNull, seen.width > 0, seen.height > 0 else {
                base.isHidden = true
                tiled.isHidden = true
                return
            }
            base.frame = frame
            base.magnificationFilter = place.showsPixels ? .nearest : .linear
            tiled.isHidden = false
            let level = levels.level(shownWidth: frame.width * place.backing)
            if level < levels.images.count - 1 {
                ask(for: Sheet(picture: sheetPicture, level: level), seen: seen, in: frame)
            } else if front != nil || !making.isEmpty || !tiles.isEmpty {
                front = nil
                removeTiles { _ in true }
            }
            arrange(seen: seen, in: frame)
            // At these sizes the graphics processor gives the pixels of the picture as they are.
            guard !place.showsPixels, !(place.isActualSize && level == 0) else { return }
            let timer = Timer(timeInterval: Self.rest, repeats: false) { [weak self] _ in self?.refine(level: level, seen: seen) }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    // MARK: Tiles

    /// The tiles of a copy that a part of the picture touches, with `margin` more on each side.
    private func places(of sheet: Sheet, seen: CGRect, in frame: CGRect, margin: Int = 0) -> [TileID] {
        guard let image = image(of: sheet) else { return [] }
        let side = CGFloat(Self.tileSide), scaleX = CGFloat(image.width) / frame.width, scaleY = CGFloat(image.height) / frame.height
        let lastColumn = (image.width - 1) / Self.tileSide, lastRow = (image.height - 1) / Self.tileSide
        func range(_ from: CGFloat, _ to: CGFloat, _ last: Int) -> ClosedRange<Int> {
            let a = min(max(Int((from / side).rounded(.down)) - margin, 0), last)
            return a...min(max(Int(((to - 0.01) / side).rounded(.down)) + margin, a), last)
        }
        let columns = range((seen.minX - frame.minX) * scaleX, (seen.maxX - frame.minX) * scaleX, lastColumn)
        let rows = range((frame.maxY - seen.maxY) * scaleY, (frame.maxY - seen.minY) * scaleY, lastRow)
        return rows.flatMap { row in columns.map { TileID(sheet: sheet, column: $0, row: row) } }
    }

    private func image(of sheet: Sheet) -> CGImage? {
        guard sheet.picture == sheetPicture, let images = levels?.images, images.indices.contains(sheet.level) else { return nil }
        return images[sheet.level]
    }

    private func ask(for sheet: Sheet, seen: CGRect, in frame: CGRect) {
        guard let image = image(of: sheet) else { return }
        let near = places(of: sheet, seen: seen, in: frame, margin: 1), wanted = Set(near), inSight = Set(places(of: sheet, seen: seen, in: frame))
        for (id, work) in making where !wanted.contains(id) {
            work.cancel()
            making[id] = nil
        }
        removeTiles { $0.sheet == sheet ? !wanted.contains($0) : $0.sheet != front }
        let screen = self.screen
        for id in near where tiles[id] == nil && making[id] == nil {
            let part = CGRect(x: id.column * Self.tileSide, y: id.row * Self.tileSide, width: Self.tileSide, height: Self.tileSide)
                .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let share = CGRect(x: part.minX / CGFloat(image.width), y: part.minY / CGFloat(image.height),
                               width: part.width / CGFloat(image.width), height: part.height / CGFloat(image.height))
            let work = BlockOperation()
            work.queuePriority = inSight.contains(id) ? .high : .low
            work.addExecutionBlock { [weak self, unowned work] in
                guard !work.isCancelled, let cut = image.cropping(to: part),
                      let drawn = PictureLevels.drawn(cut, width: cut.width, height: cut.height, screen: screen) else { return }
                DispatchQueue.main.async { self?.receive(Made(id: id, image: drawn, share: share)) }
            }
            making[id] = work
            tileQueue.addOperation(work)
        }
    }

    /// The tiles that are ready together arrive together.
    private func receive(_ tile: Made) {
        made.append(tile)
        guard made.count == 1 else { return }
        DispatchQueue.main.async { [weak self] in self?.addMade() }
    }

    private func addMade() {
        let some = made.filter { making.removeValue(forKey: $0.id) != nil }
        made.removeAll()
        guard !some.isEmpty else { return }
        withoutAnimation {
            for tile in some {
                let layer = CALayer()
                layer.contentsGravity = .resize
                layer.minificationFilter = .linear
                layer.allowsEdgeAntialiasing = false
                layer.isHidden = true
                layer.contents = tile.image
                tiled.addSublayer(layer)
                tiles[tile.id] = (layer, tile.share)
            }
            let frame = frameOnGrid, seen = frame.intersection(bounds)
            if !seen.isNull, seen.width > 0, seen.height > 0 { arrange(seen: seen, in: frame) }
        }
    }

    private func removeTiles(_ isGone: (TileID) -> Bool) {
        for (id, tile) in tiles where isGone(id) {
            tile.layer.removeFromSuperlayer()
            tiles[id] = nil
        }
        for (id, work) in making where isGone(id) {
            work.cancel()
            making[id] = nil
        }
    }

    /// Places the tiles on show. The whole picture is under them only until they cover what is in sight:
    /// where a picture lets the ground through, two copies would show more of it than one.
    private func arrange(seen: CGRect, in frame: CGRect) {
        var covers = false
        if let levels = levels {
            let level = levels.level(shownWidth: frame.width * place.backing), wanted = Sheet(picture: sheetPicture, level: level)
            if level < levels.images.count - 1 {
                let isReady = places(of: wanted, seen: seen, in: frame).allSatisfy { tiles[$0] != nil }
                if isReady || front == nil, front != wanted {
                    front = wanted
                    removeTiles { $0.sheet != wanted }
                }
                covers = isReady
            }
        }
        let area = seen.width * seen.height
        var covered: CGFloat = 0
        for (id, tile) in tiles {
            tile.layer.isHidden = id.sheet != front
            guard id.sheet == front else { continue }
            let spot = CGRect(x: frame.minX + tile.share.minX * frame.width, y: frame.maxY - tile.share.maxY * frame.height,
                              width: tile.share.width * frame.width, height: tile.share.height * frame.height)
            tile.layer.frame = spot
            tile.layer.magnificationFilter = place.showsPixels ? .nearest : .linear
            let part = spot.intersection(seen)
            if !part.isNull { covered += part.width * part.height }
        }
        base.isHidden = covers || covered >= area * 0.9999
    }

    // MARK: At rest

    /// Draws the part in sight at the pixels of the screen, away from the main thread.
    private func refine(level: Int, seen: CGRect) {
        guard let image = levels?.images[level] else { return }
        let asked = picture, place = self.place, backing = place.backing
        // The pixels of the screen that the part touches.
        let grid = CGRect(x: seen.minX * backing, y: seen.minY * backing, width: seen.width * backing, height: seen.height * backing).integral
        guard grid.width >= 1, grid.height >= 1, grid.width * grid.height < 64_000_000 else { return }
        let whole = CGRect(x: place.frame.minX * backing - grid.minX, y: place.frame.minY * backing - grid.minY,
                           width: place.frame.width * backing, height: place.frame.height * backing)
        let screen = self.screen
        copies.async { [weak self] in
            // Only the pixels that end in the part are read: of a large picture the others take long.
            let scaleX = CGFloat(image.width) / whole.width, scaleY = CGFloat(image.height) / whole.height
            let pixels = CGRect(x: -whole.minX * scaleX, y: (whole.maxY - grid.height) * scaleY, width: grid.width * scaleX, height: grid.height * scaleY)
                .insetBy(dx: -8, dy: -8).integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let part = image.cropping(to: pixels),
                  let context = PictureLevels.context(for: image, width: Int(grid.width), height: Int(grid.height), screen: screen, isFilled: false) else { return }
            context.interpolationQuality = .high
            context.draw(part, in: CGRect(x: whole.minX + pixels.minX / scaleX, y: whole.maxY - pixels.maxY / scaleY,
                                          width: pixels.width / scaleX, height: pixels.height / scaleY))
            guard let drawn = context.makeImage() else { return }
            DispatchQueue.main.async {
                guard let self = self, self.picture == asked, self.place == place else { return }
                self.withoutAnimation {
                    self.still.contents = drawn
                    self.still.frame = CGRect(x: grid.minX / backing, y: grid.minY / backing, width: grid.width / backing, height: grid.height / backing)
                    self.still.isHidden = false
                    self.base.isHidden = true
                    self.tiled.isHidden = true
                }
            }
        }
    }

    // MARK: For the checks

    /// The part in sight is the one drawn at its best.
    var isAtRest: Bool { !still.isHidden }
    /// The width in pixels of the copy in sight.
    var copyWidth: Int { (base.isHidden ? front.flatMap(image(of:)) : nil)?.width ?? levels?.images.last?.width ?? 0 }
    /// Pixels the graphics processor has in tiles.
    var tilePixels: Int { tiles.count * Self.tileSide * Self.tileSide }
}
