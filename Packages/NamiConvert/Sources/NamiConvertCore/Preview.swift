import Foundation
import CoreImage
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// A picture to show, and the size of what it stands for.
public struct PreviewImage: @unchecked Sendable {
    public let image: CGImage
    /// Size in pixels of the whole picture: the original, or the file the conversion would write.
    public let pixelSize: CGSize
}

/// Where a file of the batch goes and what it is called, as known before the work.
public struct PlannedOutput: Hashable, Sendable {
    public let source: URL
    /// The destination folder, or nil when the settings give none.
    public let folder: URL?
    /// The name asked for. The size of the result, where the pattern has it, is a question mark,
    /// and a name that is taken gets `_1`, `_2`... when the file is written.
    public let name: String
}

extension NamiConverter {
    /// Largest picture a preview holds in memory. A larger one is shown reduced to this area.
    public static let largestPreview = 120_000_000.0

    /// The longest side of a preview of a picture of this size: `maxSide`, or every pixel within the largest area.
    private static func side(_ size: CGSize, maxSide: Int?) -> Int {
        let longest = max(size.width, size.height), area = Double(size.width) * Double(size.height)
        let whole = area > largestPreview ? Double(longest) * (largestPreview / area).squareRoot() : Double(longest)
        return max(16, min(maxSide ?? .max, safeInt(whole.rounded(.up))))
    }

    /// The original as it enters the chain, straightened, no larger than `maxSide` pixels. Without
    /// `maxSide` it has all its pixels.
    public func originalPreview(of url: URL, maxSide: Int?) throws -> PreviewImage {
        try originalPreview(of: SourceImage(url: url, vector: kit.vector), maxSide: maxSide)
    }

    func originalPreview(of src: SourceImage, maxSide: Int?) throws -> PreviewImage {
        if src.held != nil {
            // The pixels are already in memory: the recipe that changes nothing gives the original.
            var output = OutputSettings()
            output.format = .png
            return try resultPreview(of: src, recipe: Recipe(output: output), index: 0, maxSide: maxSide, isCancelled: nil)
        }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: Self.side(src.displaySize, maxSide: maxSide),
                                        kCGImageSourceShouldCacheImmediately: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(src.source, src.primaryIndex, options as CFDictionary) else {
            throw NamiConvertError.unreadableImage
        }
        return PreviewImage(image: image, pixelSize: src.displaySize)
    }

    /// What the recipe makes of a file, no larger than `maxSide` pixels, without writing anything:
    /// the first frame after the resize and the chain, on the ground of a format without
    /// transparency. Without `maxSide` it has all its pixels. The compression of the format is not applied.
    public func resultPreview(of url: URL, recipe: Recipe, index: Int = 0, maxSide: Int?) throws -> PreviewImage {
        try resultPreview(of: SourceImage(url: url, vector: kit.vector), recipe: recipe, index: index, maxSide: maxSide, isCancelled: nil)
    }

    /// `isCancelled` is asked before every action and before the pixels are made: the work then ends with
    /// `NamiConvertError.cancelled`.
    func resultPreview(of src: SourceImage, recipe unchecked: Recipe, index: Int, maxSide: Int?, isCancelled: (() -> Bool)?) throws -> PreviewImage {
        let recipe = unchecked.sanitized()
        let output = recipe.output
        let job = FileJob(kit: kit, recipe: recipe)
        let format = OutputFormat.resolved(output.format, sourceType: src.typeIdentifier)
        var settings = output
        if !format.keepsOrientation { settings.autoOrient = true }
        return try autoreleasepool {
            var w = try src.working(frame: src.primaryIndex, output: settings)
            let file = FileContext(url: src.url, index: index, sourceSize: src.displaySize, metadata: src.metadata, batchDate: Date())
            let runner = ActionRunner(kit: kit, namer: FileNamer(counterStart: output.counterStart))
            runner.isCancelled = isCancelled
            try runner.run(recipe.steps, on: &w, file: file)
            let plan = try job.plan(for: w, format: format)
            var image = kit.normalized(w.image)
            // An orientation left in the file is the way a viewer shows it.
            if w.orientation != .up { image = kit.normalized(image.oriented(w.orientation)) }
            let full = image.extent
            if plan.lightOnly {
                let light = CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0)
                image = image.applyingFilter("CIColorMatrix", parameters: ["inputRVector": light, "inputGVector": light, "inputBVector": light])
                    .cropped(to: full)
            }
            if !format.supportsAlpha {
                var ground = output.flattenColor
                ground.alpha = 1
                image = image.composited(over: kit.solid(ground, full)).cropped(to: full)
            }
            let scale = min(1, CGFloat(Self.side(full.size, maxSide: maxSide)) / max(full.width, full.height))
            if scale < 1 {
                image = kit.resize(image, width: max(1, safeInt((full.width * scale).rounded())),
                                   height: max(1, safeInt((full.height * scale).rounded())), filter: .lanczos, linearLight: false)
                image = kit.normalized(image)
            }
            // The colors are shown in the space the file would have, where a screen can show it.
            let space = plan.space.model == .rgb ? plan.space : ColorSpaces.sRGB
            if isCancelled?() == true { throw NamiConvertError.cancelled }
            // The pixels are made here and now: an image Core Image still has to render would do its work on
            // the main thread, when it is drawn.
            let pixels = try RawFrame(width: safeInt(image.extent.width), height: safeInt(image.extent.height), channels: 4, deep: false)
            try kit.render(image, from: image.extent, into: pixels, space: space)
            return PreviewImage(image: try pixels.makeImage(space: space, opaque: pixels.scanOpaque()), pixelSize: full.size)
        }
    }

    /// The folder and the name of every output file, in the order of `urls`, without doing the work.
    /// The originals are opened only when the pattern of the name reads something from inside them.
    /// `isCancelled` is asked before each file: the list returned then stops there.
    public func plannedOutputs(_ urls: [URL], recipe unchecked: Recipe, batchDate: Date = Date(),
                               isCancelled: (() -> Bool)? = nil) -> [PlannedOutput] {
        let output = unchecked.sanitized().output
        let base = Self.commonDirectory(urls)
        let namer = FileNamer(counterStart: output.counterStart)
        let readsContent = FileNamer.readsContent(output.filenamePattern)
        let pattern = FileNamer.hidingResultSizes(output.filenamePattern)
        var planned: [PlannedOutput] = []
        planned.reserveCapacity(urls.count)
        for (index, url) in urls.enumerated() {
            if isCancelled?() == true { break }
            let type = VectorImages.handles(url) ? VectorImages.typeIdentifier : UTType(filenameExtension: url.pathExtension)?.identifier
            let format = OutputFormat.resolved(output.format, sourceType: type)
            let ext = output.format == .sameAsSource ? format.fileExtension(keeping: url.pathExtension) : format.fileExtension
            let read = readsContent ? FileContext(reading: url, index: index, batchDate: batchDate) : nil
            let file = read ?? FileContext(url: url, index: index, sourceSize: .zero, batchDate: batchDate)
            let name = namer.fileName(pattern: pattern, file: file, outputSize: .zero, ext: ext, letterCase: output.letterCase)
            planned.append(PlannedOutput(source: url, folder: try? destinationDirectory(for: url, output: output, base: base), name: name))
        }
        return planned
    }
}

/// Makes the pictures of a window. It keeps in memory the originals it has decoded: decoding a file is most
/// of the work on its picture, and a change of the recipe does not repeat it. A picture is made with every
/// pixel of the original and reduced at the end: it is the one the conversion gives, but for the rounding of
/// a value here and there.
public final class PreviewSession: @unchecked Sendable {
    /// An original as it is on disk now: a file written again is another one.
    private struct Key: Hashable {
        let path: String
        let modified: Date?
        let size: Int?

        init(_ url: URL) {
            let fresh = URL(fileURLWithPath: url.path)
            let values = try? fresh.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            path = url.path; modified = values?.contentModificationDate; size = values?.fileSize
        }
    }

    private let converter: NamiConverter
    /// Most memory the originals take, in bytes. An original that needs more on its own is not kept.
    public let memoryLimit: UInt64
    /// The originals in memory, the last one used at the end.
    private var kept: [(key: Key, source: SourceImage, bytes: UInt64)] = []
    private var opening = Set<Key>()
    /// Tells apart what was being opened before `removeAll` from what comes after.
    private var generation = 0
    private let lock = NSCondition()

    public init(converter: NamiConverter, memoryLimit: UInt64? = nil) {
        self.converter = converter
        self.memoryLimit = memoryLimit ?? min(ProcessInfo.processInfo.physicalMemory / 8, 1_536 << 20)
    }

    /// The original as it enters the chain (see `NamiConverter.originalPreview`).
    public func original(of url: URL, maxSide: Int?, isCancelled: (() -> Bool)? = nil) throws -> PreviewImage {
        try converter.originalPreview(of: source(url, isCancelled: isCancelled), maxSide: maxSide)
    }

    /// What the recipe makes of a file (see `NamiConverter.resultPreview`). When `isCancelled` says so the work
    /// ends with `NamiConvertError.cancelled`; an original being decoded is finished and kept all the same.
    public func result(of url: URL, recipe: Recipe, index: Int = 0, maxSide: Int?, isCancelled: (() -> Bool)? = nil) throws -> PreviewImage {
        try converter.resultPreview(of: source(url, isCancelled: isCancelled), recipe: recipe, index: index, maxSide: maxSide, isCancelled: isCancelled)
    }

    /// Frees the memory of the originals.
    public func removeAll() {
        lock.lock()
        kept.removeAll()
        generation += 1
        lock.unlock()
        converter.kit.context.clearCaches()
    }

    /// Memory the originals take now, in bytes.
    public var usedMemory: UInt64 {
        lock.lock(); defer { lock.unlock() }
        return kept.reduce(0) { $0 + $1.bytes }
    }

    private func source(_ url: URL, isCancelled: (() -> Bool)?) throws -> SourceImage {
        let key = Key(url)
        lock.lock()
        while true {
            if let i = kept.firstIndex(where: { $0.key == key }) {
                let entry = kept.remove(at: i)
                kept.append(entry)
                lock.unlock()
                return entry.source
            }
            // Another request is decoding the same file: its work is waited for, not repeated.
            guard opening.contains(key) else { break }
            if isCancelled?() == true { lock.unlock(); throw NamiConvertError.cancelled }
            lock.wait(until: Date().addingTimeInterval(0.05))
        }
        if isCancelled?() == true { lock.unlock(); throw NamiConvertError.cancelled }
        opening.insert(key)
        let started = generation
        lock.unlock()

        let opened = Result { try autoreleasepool { () -> SourceImage in
            let src = try SourceImage(url: url, vector: converter.kit.vector)
            guard SourceImage.heldBytes(src.pixelSize) <= Double(memoryLimit) else { return src }
            return try src.holdingPixels(converter.kit)
        } }

        lock.lock()
        opening.remove(key)
        if case .success(let src) = opened, let held = src.held, started == generation {
            // An older version of the same file has no more use.
            kept.removeAll { $0.key.path == key.path }
            kept.append((key, src, held.bytes))
            var used = kept.reduce(0) { $0 + $1.bytes }
            while used > memoryLimit, kept.count > 1 { used -= kept.removeFirst().bytes }
        }
        lock.broadcast()
        lock.unlock()
        return try opened.get()
    }
}
