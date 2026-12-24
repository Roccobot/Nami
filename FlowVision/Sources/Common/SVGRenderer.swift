//
//  SVGRenderer.swift
//  Nami
//
//  Draws a part of a vector file at a given size, away from the main thread.
//

import AppKit
import IOSurface

/// A rectangle of a drawing whose whole measures `fullWidth` x `fullHeight` pixels. Whole pixels,
/// counted from the top left corner of the drawing as the file has it, not turned nor mirrored.
struct SVGRegion: Equatable {
    var fullWidth: Int
    var fullHeight: Int
    var x: Int
    var y: Int
    var width: Int
    var height: Int

    /// The longest side of a whole drawing in pixels: far beyond any zoom, it keeps the products
    /// of two sides within an Int whatever size a file declares.
    static let longestSide = 1_000_000.0

    init(fullWidth: Int, fullHeight: Int, x: Int, y: Int, width: Int, height: Int) {
        self.fullWidth = fullWidth
        self.fullHeight = fullHeight
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// The whole of a drawing `width` x `height` pixels large, rounded and at least 1 x 1.
    init(wholeWidth width: Double, height: Double) {
        func side(_ value: Double) -> Int {
            value.isFinite ? Int(min(max(value.rounded(), 1), Self.longestSide)) : 1
        }
        self.init(fullWidth: side(width), fullHeight: side(height), x: 0, y: 0, width: side(width), height: side(height))
    }

    /// The whole of a drawing of `size` points with its longest side `length` pixels long.
    init(fitting size: NSSize, length: Double) {
        let scale = length / max(size.width, size.height)
        self.init(wholeWidth: size.width * scale, height: size.height * scale)
    }

    var isWhole: Bool { x == 0 && y == 0 && width == fullWidth && height == fullHeight }
    var pixels: Int { width * height }

    func hasSameScale(as other: SVGRegion) -> Bool {
        fullWidth == other.fullWidth && fullHeight == other.fullHeight
    }

    func contains(_ other: SVGRegion) -> Bool {
        hasSameScale(as: other) && x <= other.x && y <= other.y
            && x + width >= other.x + other.width && y + height >= other.y + other.height
    }

    /// The rectangle as a share of the whole drawing, from its top left corner.
    var unit: CGRect {
        CGRect(x: CGFloat(x) / CGFloat(fullWidth), y: CGFloat(y) / CGFloat(fullHeight),
               width: CGFloat(width) / CGFloat(fullWidth), height: CGFloat(height) / CGFloat(fullHeight))
    }
}

/// The pixels of a region, in memory shared with the window server: setting them as the contents
/// of a layer costs the main thread nothing, where a CGImage of the same size is copied there.
final class SVGBitmap {
    let region: SVGRegion
    let surface: IOSurface

    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    /// The largest side of a texture.
    static let longestSide = 16_384
    private static let format = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    init?(region: SVGRegion) {
        let bytesPerRow = IOSurfaceAlignProperty(kIOSurfaceBytesPerRow, region.width * 4)
        guard let surface = IOSurface(properties: [.width: region.width, .height: region.height, .bytesPerElement: 4,
                                                   .bytesPerRow: bytesPerRow, .pixelFormat: 0x42475241 /* BGRA */]) else { return nil }
        if let space = Self.colorSpace.copyPropertyList() {
            IOSurfaceSetValue(surface, kIOSurfaceColorSpace, space)
        }
        self.region = region
        self.surface = surface
    }

    var bytes: Int { surface.bytesPerRow * region.height }

    func lock() { surface.lock(options: [], seed: nil) }
    func unlock() { surface.unlock(options: [], seed: nil) }

    /// A context over `rows` (counted from the top) of the locked surface.
    func context(rows: Range<Int>) -> CGContext? {
        CGContext(data: surface.baseAddress + rows.lowerBound * surface.bytesPerRow, width: region.width, height: rows.count,
                  bitsPerComponent: 8, bytesPerRow: surface.bytesPerRow, space: Self.colorSpace, bitmapInfo: Self.format)
    }

    /// A bitmap with the pixels of `image`, which covers the same region.
    convenience init?(region: SVGRegion, image: CGImage) {
        self.init(region: region)
        lock()
        defer { unlock() }
        guard let context = context(rows: 0..<region.height) else { return nil }
        context.setBlendMode(.copy)
        context.interpolationQuality = image.width == region.width && image.height == region.height ? .none : .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: region.width, height: region.height))
    }

    /// A copy of the pixels as an image.
    func makeImage() -> CGImage? {
        surface.lock(options: .readOnly, seed: nil)
        defer { surface.unlock(options: .readOnly, seed: nil) }
        return context(rows: 0..<region.height)?.makeImage()
    }
}

/// A rendering on its way. Its completion always runs, with nil once cancelled.
final class SVGRenderTask {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock(); cancelled = true; lock.unlock()
    }
}

/// A thumbnail to replace: WebKit is late, and AppKit's drawing takes its place in the meantime.
final class SVGDraftImage: NSImage {}

enum SVGRenderer {
    enum Priority { case large, preload, thumbnail }

    /// Posted on the main thread with the file URL as object when a thumbnail is ready after the
    /// grid stopped waiting for it; the image is in `userInfo` under `imageKey`.
    static let thumbnailDidRender = Notification.Name("NamiSVGThumbnailDidRender")
    static let imageKey = "image"

    // MARK: Asynchronous rendering

    private static let largeQueue = DispatchQueue(label: "nami.svg.large", qos: .userInteractive, attributes: .concurrent)
    private static let preloadQueue = DispatchQueue(label: "nami.svg.preload", qos: .utility)

    /// Draws `region` and calls `completion` on the main thread.
    @discardableResult
    static func render(_ document: SVGDocument, _ region: SVGRegion, priority: Priority,
                       completion: @escaping (SVGBitmap?) -> Void) -> SVGRenderTask {
        let task = SVGRenderTask()
        func drawWithAppKit() {
            guard priority == .large else {
                preloadQueue.async {
                    largeWork.waitUntilIdle()
                    // A file that keeps AppKit busy does not stop the preloads behind it
                    let isDone = DispatchSemaphore(value: 0)
                    DispatchQueue.global(qos: .utility).async {
                        let bitmap = draw(document, region, isParallel: false, task: task)
                        isDone.signal()
                        DispatchQueue.main.async { completion(task.isCancelled ? nil : bitmap) }
                    }
                    _ = isDone.wait(timeout: .now() + appKitTimeout)
                }
                return
            }
            largeWork.begin()
            largeQueue.async {
                // What WebKit could not draw may never end here either: one thread is enough for it
                let bitmap = draw(document, region, isParallel: document.engine == .appKit, task: task)
                largeWork.end()
                DispatchQueue.main.async { completion(task.isCancelled ? nil : bitmap) }
            }
        }
        guard document.engine == .webKit else {
            drawWithAppKit()
            return task
        }
        SVGTextRenderer.render(document, region, lane: priority == .large ? .large : .background, task: task) { bitmap in
            if bitmap == nil && !task.isCancelled {
                drawWithAppKit()
            } else {
                DispatchQueue.main.async { completion(task.isCancelled ? nil : bitmap) }
            }
        }
        return task
    }

    // MARK: AppKit

    /// Draws `region` with AppKit on the calling thread. The representation is asked directly:
    /// `NSImage` would draw the whole image at the zoomed size and then keep the visible part.
    /// `isParallel` splits a large region into bands drawn at the same time; a cancelled task
    /// stops at the next band.
    static func draw(_ document: SVGDocument, _ region: SVGRegion, isParallel: Bool, task: SVGRenderTask? = nil) -> SVGBitmap? {
        guard task?.isCancelled != true, let bitmap = SVGBitmap(region: region), let ticket = document.beginDrawing() else { return nil }
        defer { document.endDrawing(ticket) }
        var bands = 1
        if isParallel && !document.hasFilters && region.pixels > 500_000 {
            let threads = max(1, min(8, ProcessInfo.processInfo.activeProcessorCount - 2))
            // Every band of a large file parses its own copy the first time
            bands = document.data.count > 1_000_000 ? min(4, threads) : threads
        }
        bands = min(bands, region.height)
        let failure = SVGRenderTask()
        bitmap.lock()
        DispatchQueue.concurrentPerform(iterations: bands) { band in
            guard task?.isCancelled != true, !failure.isCancelled else { return }
            let rows = (region.height * band / bands)..<(region.height * (band + 1) / bands)
            let isDrawn = autoreleasepool {
                document.withRepresentation { rep in draw(rep, region, rows: rows, in: bitmap) } ?? false
            }
            if !isDrawn { failure.cancel() }
        }
        bitmap.unlock()
        return failure.isCancelled || task?.isCancelled == true ? nil : bitmap
    }

    private static func draw(_ rep: NSImageRep, _ region: SVGRegion, rows: Range<Int>, in bitmap: SVGBitmap) -> Bool {
        guard let context = bitmap.context(rows: rows) else { return false }
        context.clear(CGRect(x: 0, y: 0, width: region.width, height: rows.count))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        return rep.draw(in: NSRect(x: -region.x, y: region.y + rows.upperBound - region.fullHeight,
                                   width: region.fullWidth, height: region.fullHeight))
    }

    /// Thumbnails and preloads leave the processors to the large view while it draws.
    private static let largeWork = SVGWorkGate()

    // MARK: Thumbnails

    /// Longest side of a thumbnail in pixels when the grid does not say its size.
    private static let thumbnailLength = 768.0
    /// How long the grid waits for WebKit, and for AppKit: other thumbnails are queued behind.
    private static let webKitTimeout: TimeInterval = 2.5
    private static let appKitTimeout: TimeInterval = 5

    /// The thumbnail of a file for a cell of `size` points, as a bitmap: the grid draws it on the
    /// main thread. Blocks the calling thread for a limited time; what comes later is announced
    /// by `thumbnailDidRender`.
    static func thumbnail(of url: URL, size: NSSize?) -> NSImage? {
        guard let document = SVGDocument.load(url) else { return nil }
        let length = size.map { min(max(max($0.width, $0.height) * 2, 256), 1536) } ?? thumbnailLength
        let region = SVGRegion(fitting: document.size, length: length)
        var isDraft = false
        if document.engine == .webKit && !Thread.isMainThread {
            let result = wait(webKitTimeout, for: url) { finish in
                SVGTextRenderer.render(document, region, lane: .background, task: SVGRenderTask()) { bitmap in
                    finish(bitmap.flatMap { makeImage($0, document, NSImage.self) })
                }
            }
            if case .done(let image?) = result { return image }
            if case .late = result { isDraft = true }
        }
        let type = isDraft ? SVGDraftImage.self : NSImage.self
        let result = wait(appKitTimeout, for: url) { finish in
            DispatchQueue.global(qos: .userInitiated).async {
                largeWork.waitUntilIdle()
                finish(draw(document, region, isParallel: false).flatMap { makeImage($0, document, type) })
            }
        }
        if case .done(let image) = result { return image }
        return nil
    }

    /// Waits for `work` to finish, and announces a thumbnail that comes too late.
    private static func wait(_ timeout: TimeInterval, for url: URL, work: (@escaping (NSImage?) -> Void) -> Void) -> SVGThumbnailWait.Result {
        let wait = SVGThumbnailWait()
        work { image in
            guard !wait.finish(image), let image else { return }
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: thumbnailDidRender, object: url, userInfo: [imageKey: image])
            }
        }
        return wait.result(within: timeout)
    }

    private static func makeImage<T: NSImage>(_ bitmap: SVGBitmap, _ document: SVGDocument, _ type: T.Type) -> T? {
        guard let cgImage = bitmap.makeImage() else { return nil }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        rep.size = document.size
        let image = T(size: document.size)
        image.addRepresentation(rep)
        return image
    }

    // MARK: Whole drawings kept for the large view

    /// Longest side of the first drawing shown when a file opens.
    static let baseLength = 2048.0

    private static let bases: NSCache<NSString, SVGBitmap> = {
        let cache = NSCache<NSString, SVGBitmap>()
        cache.totalCostLimit = 256 * 1024 * 1024
        return cache
    }()

    /// The last whole drawing of a document, at whatever size it was made.
    static func base(of document: SVGDocument) -> SVGBitmap? { bases.object(forKey: document.key as NSString) }

    static func keepBase(_ bitmap: SVGBitmap, of document: SVGDocument) {
        bases.setObject(bitmap, forKey: document.key as NSString, cost: bitmap.bytes)
    }

    static func forgetBase(of document: SVGDocument) { bases.removeObject(forKey: document.key as NSString) }

    /// Draws a file that may be opened next, as large as a view of `box` pixels shows it. Call it
    /// from any thread.
    static func preload(_ url: URL, within box: CGSize) {
        preloadQueue.async {
            guard let document = SVGDocument.load(url), !document.isTooLargeForAppKit, base(of: document) == nil else { return }
            let size = document.size
            let fitted = max(size.width, size.height) * min(box.width / size.width, box.height / size.height)
            let length = fitted >= 1 ? min(fitted, baseLength) : baseLength
            render(document, SVGRegion(fitting: size, length: length), priority: .preload) { bitmap in
                if let bitmap, base(of: document) == nil { keepBase(bitmap, of: document) }
            }
        }
    }

    /// The whole file as a bitmap, for text recognition and the like.
    static func image(of url: URL) -> NSImage? {
        guard let document = SVGDocument.load(url) else { return nil }
        if let base = base(of: document) { return makeImage(base, document, NSImage.self) }
        let region = SVGRegion(fitting: document.size, length: baseLength)
        return draw(document, region, isParallel: true).flatMap { makeImage($0, document, NSImage.self) }
    }
}

/// Lets background drawings wait for those of the large view, up to two seconds from when the
/// last one started.
private final class SVGWorkGate {
    private let condition = NSCondition()
    private var running = 0
    private var limit = Date.distantPast

    func begin() {
        condition.lock()
        running += 1
        limit = Date().addingTimeInterval(2)
        condition.unlock()
    }

    func end() {
        condition.lock(); running -= 1; condition.broadcast(); condition.unlock()
    }

    func waitUntilIdle() {
        condition.lock()
        defer { condition.unlock() }
        while running > 0, limit.timeIntervalSinceNow > 0 { condition.wait(until: limit) }
    }
}

/// A thread waiting for a thumbnail, and whether it gave up before the thumbnail came.
private final class SVGThumbnailWait {
    enum Result { case late, done(NSImage?) }

    private let condition = NSCondition()
    private var image: NSImage?
    private var isFinished = false
    private var hasGivenUp = false

    /// Hands over the image; false when nobody is waiting any more.
    func finish(_ image: NSImage?) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        if hasGivenUp { return false }
        self.image = image
        isFinished = true
        condition.signal()
        return true
    }

    func result(within timeout: TimeInterval) -> Result {
        condition.lock()
        defer { condition.unlock() }
        let limit = Date().addingTimeInterval(timeout)
        while !isFinished {
            if !condition.wait(until: limit) && !isFinished {
                hasGivenUp = true
                return .late
            }
        }
        return .done(image)
    }
}
