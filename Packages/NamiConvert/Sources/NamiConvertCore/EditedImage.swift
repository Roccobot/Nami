import Foundation
import CoreImage
import CoreGraphics
import ImageIO

/// The format of the copy an editor writes.
public enum EditedFormat: Equatable, Sendable {
    case png
    case webp(lossless: Bool, quality: Int)

    /// The format of the engine, with its settings.
    var output: (OutputFormat, FormatSettings) {
        var settings = FormatSettings()
        switch self {
        case .png: return (.png, settings)
        case .webp(let lossless, let quality):
            settings.webp.lossless = lossless
            settings.webp.quality = quality
            return (.webp, settings)
        }
    }

    public var fileExtension: String { self == .png ? "png" : "webp" }

    /// Longest side a file of this format can have, in pixels.
    public var maxSide: Int? { output.0.maxPixelSide }
}

/// Why an editor did not write a copy.
public enum EditedImageError: Error, Equatable, Sendable {
    /// The destination is the original itself, reached by its own path or through a link or an alias.
    case wouldReplaceOriginal
}

/// An original opened once by an editor: it gives the pictures to show, with the modules of the
/// converter applied, and it writes finished pictures with the metadata, the profile and the dates
/// of that original. The original itself is never written.
public final class EditSource: @unchecked Sendable {
    public let url: URL
    /// Size of the picture as it is seen, with its orientation applied, in pixels.
    public let pixelSize: CGSize
    /// Frames of an animation or pages of a document: only the main one is edited.
    public let frameCount: Int
    /// Bits per channel of the original.
    public let bitDepth: Int
    /// The original is a drawing, turned into pixels when it was opened.
    public let isVector: Bool

    private let converter: NamiConverter
    private let source: SourceImage
    private let lock = NSLock()
    /// The same original with its pixels in memory: made the first time a module needs them.
    private var heldSource: SourceImage?
    /// Reduced copies of the original for the quick previews, by their longest side.
    private var reduced: (side: Int, image: CIImage, scale: CGFloat)?

    private var kit: ImageToolkit { converter.kit }

    public init(url: URL, converter: NamiConverter) throws {
        source = try SourceImage(url: url, vector: converter.kit.vector)
        self.url = url
        self.converter = converter
        pixelSize = source.displaySize
        frameCount = source.frameCount
        bitDepth = source.bitDepth
        isVector = VectorImages.handles(url)
        try converter.kit.limits.check(width: pixelSize.width, height: pixelSize.height)
    }

    // MARK: Pictures to show

    /// The original as it is, straightened, no larger than `maxSide` pixels.
    public func original(maxSide: Int? = nil) throws -> CGImage {
        try converter.originalPreview(of: source, maxSide: maxSide).image
    }

    /// The original after these modules, as the copy will have it: the work is done on every pixel
    /// and reduced at the end.
    public func adjusted(_ steps: [ActionStep], maxSide: Int? = nil, isCancelled: (() -> Bool)? = nil) throws -> CGImage {
        try converter.resultPreview(of: pixels(), recipe: Self.recipe(steps, GeneralSettings(), .png), index: 0,
                                    maxSide: maxSide, isCancelled: isCancelled).image
    }

    /// A fast likeness of `adjusted`, for a slider while it moves: the modules work on a reduced copy
    /// of the original, with the measures in pixels reduced as much.
    public func quickAdjusted(_ steps: [ActionStep], maxSide: Int, isCancelled: (() -> Bool)? = nil) throws -> CGImage {
        let src = try pixels()
        return try autoreleasepool {
            var w = try src.working(frame: src.primaryIndex, output: Self.recipe([], GeneralSettings(), .png).output)
            let small = try reducedCopy(of: w, side: maxSide)
            w.image = small.image
            let scaled = steps.map { step -> ActionStep in
                guard step.kind == .unsharpMask else { return step }
                var s = step
                s.params["radius"] = .number(max(step.number("radius") * Double(small.scale), 0.1))
                return s
            }
            let runner = ActionRunner(kit: kit, namer: FileNamer(counterStart: 1))
            runner.isCancelled = isCancelled
            try runner.run(scaled, on: &w, file: FileContext(url: url, index: 0, sourceSize: pixelSize, metadata: nil, batchDate: Date()))
            if isCancelled?() == true { throw NamiConvertError.cancelled }
            let space = Self.screenSpace(w.sourceColorSpace)
            let image = kit.normalized(w.image)
            let frame = try RawFrame(width: safeInt(image.extent.width), height: safeInt(image.extent.height), channels: 4, deep: false)
            try kit.render(image, from: image.extent, into: frame, space: space)
            return try frame.makeImage(space: space, opaque: frame.scanOpaque())
        }
    }

    /// The original for the modules, with its pixels in memory when there is room for them.
    private func pixels() throws -> SourceImage {
        lock.lock(); defer { lock.unlock() }
        if let held = heldSource { return held }
        guard SourceImage.heldBytes(source.pixelSize) <= Double(ProcessInfo.processInfo.physicalMemory / 8) else { return source }
        let held = try source.holdingPixels(kit)
        heldSource = held
        return held
    }

    private func reducedCopy(of w: WorkingImage, side: Int) throws -> (image: CIImage, scale: CGFloat) {
        lock.lock(); defer { lock.unlock() }
        if let known = reduced, known.side == side { return (known.image, known.scale) }
        let whole = kit.normalized(w.image)
        let scale = min(1, CGFloat(side) / max(whole.extent.width, whole.extent.height))
        var small = whole
        if scale < 1 {
            small = kit.normalized(kit.resize(whole, width: max(1, safeInt((whole.extent.width * scale).rounded())),
                                              height: max(1, safeInt((whole.extent.height * scale).rounded())), filter: .lanczos, linearLight: false))
        }
        // The reduction is done once, in the numbers the modules work in.
        let width = safeInt(small.extent.width), height = safeInt(small.extent.height), row = width * 8
        guard let bytes = calloc(height, row) else { throw NamiConvertError.imageTooLarge }
        kit.context.render(small, toBitmap: bytes, rowBytes: row, bounds: small.extent, format: .RGBAh, colorSpace: ColorSpaces.linearSRGB)
        let data = Data(bytesNoCopy: bytes, count: row * height, deallocator: .free)
        let image = CIImage(bitmapData: data, bytesPerRow: row, size: CGSize(width: width, height: height), format: .RGBAh, colorSpace: ColorSpaces.linearSRGB)
        reduced = (side, image, scale)
        return (image, scale)
    }

    /// Frees the pixels kept for the modules.
    public func releasePixels() {
        lock.lock(); defer { lock.unlock() }
        heldSource = nil
        reduced = nil
    }

    private static func screenSpace(_ space: CGColorSpace) -> CGColorSpace {
        space.model == .rgb && space.supportsOutput ? space : ColorSpaces.sRGB
    }

    private static func recipe(_ steps: [ActionStep], _ general: GeneralSettings, _ format: EditedFormat) -> Recipe {
        var output = OutputSettings()
        general.apply(to: &output)
        (output.format, output.formats) = format.output
        // What is drawn on the picture is placed on the picture as it is seen.
        output.autoOrient = true
        output.keepAnimation = false
        return Recipe(actions: steps, output: output)
    }

    // MARK: The copy

    /// Draws on the finished pixels. The context has one unit for each pixel and its origin at the bottom
    /// left. `photo` is the picture without what is drawn: it shares the memory of the context, so it is
    /// to be read before the first stroke.
    public typealias Overlay = (_ context: CGContext, _ size: CGSize, _ photo: CGImage) throws -> Void

    /// The pixels of the copy: the original after the modules, in its own size, profile and depth, with
    /// what `overlay` draws on it.
    public func rendered(_ steps: [ActionStep], general: GeneralSettings = GeneralSettings(), format: EditedFormat = .png,
                         overlay: Overlay? = nil) throws -> CGImage {
        try produce(steps, general, format, overlay).image
    }

    private struct Product {
        let image: CGImage
        let metadata: CGMutableImageMetadata
        let dpi: Double
    }

    private func produce(_ steps: [ActionStep], _ general: GeneralSettings, _ format: EditedFormat, _ overlay: Overlay?) throws -> Product {
        try autoreleasepool {
            let recipe = Self.recipe(steps, general, format).sanitized()
            let job = FileJob(kit: kit, recipe: recipe)
            let output = recipe.output.format
            var w = try source.working(frame: source.primaryIndex, output: recipe.output)
            let file = FileContext(url: url, index: 0, sourceSize: pixelSize, metadata: source.metadata, batchDate: Date())
            try ActionRunner(kit: kit, namer: FileNamer(counterStart: 1)).run(recipe.steps, on: &w, file: file)
            if let side = output.maxPixelSide, max(w.width, w.height) > side { throw NamiConvertError.sideTooLong(output.fileKind, side) }
            var plan = try job.plan(for: w, format: output)
            if overlay != nil, plan.gray {
                // What is drawn has colors, and a gray file has no room for them.
                plan = RenderPlan(space: ColorSpaces.sRGB, label: ColorSpaces.sRGB, deep: plan.deep, gray: false, intent: plan.intent, lightOnly: false)
            }
            let frame = try job.renderRaw(w, format: output, plan: plan)
            guard let overlay = overlay else {
                return Product(image: try frame.makeImage(space: plan.label, opaque: frame.isOpaque), metadata: w.metadata, dpi: w.dpi)
            }
            let size = CGSize(width: frame.width, height: frame.height)
            let bits = plan.deep ? 16 : 8
            let info = CGImageAlphaInfo.premultipliedLast.rawValue | (plan.deep ? CGBitmapInfo.byteOrder16Little.rawValue : 0)
            guard let context = CGContext(data: frame.bytes, width: frame.width, height: frame.height, bitsPerComponent: bits,
                                          bytesPerRow: frame.rowBytes, space: plan.space, bitmapInfo: info),
                  let provider = CGDataProvider(dataInfo: nil, data: frame.bytes, size: frame.byteCount, releaseData: { _, _, _ in }),
                  let photo = CGImage(width: frame.width, height: frame.height, bitsPerComponent: bits, bitsPerPixel: bits * 4,
                                      bytesPerRow: frame.rowBytes, space: plan.space, bitmapInfo: CGBitmapInfo(rawValue: info),
                                      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
                throw NamiConvertError.renderFailed
            }
            try overlay(context, size, photo)
            context.flush()
            // An opaque picture stays so whatever is drawn on it.
            let opaque = frame.isOpaque || frame.scanOpaque()
            return Product(image: try frame.makeImage(space: plan.label, opaque: opaque), metadata: w.metadata, dpi: w.dpi)
        }
    }

    /// Writes the copy. The file is made beside its destination and takes its place only when it is whole.
    /// It throws `EditedImageError.wouldReplaceOriginal`, and writes nothing, when the destination is the original.
    public func write(_ steps: [ActionStep], general: GeneralSettings, format: EditedFormat, to destination: URL,
                      overlay: Overlay? = nil) throws {
        guard !isOriginal(destination) else { throw EditedImageError.wouldReplaceOriginal }
        let product = try produce(steps, general, format, overlay)
        let recipe = Self.recipe(steps, general, format).sanitized()
        let output = recipe.output.format
        let job = FileJob(kit: kit, recipe: recipe, encoderThreads: max(2, ProcessInfo.processInfo.activeProcessorCount / 2))
        Self.setCommonTags(product.metadata, dpi: product.dpi)
        var options = recipe.output.formats.imageProperties(for: output)
        options[kCGImagePropertyDPIWidth] = product.dpi
        options[kCGImagePropertyDPIHeight] = product.dpi
        options[kCGImagePropertyOrientation] = 1
        let rendered = FileJob.Rendered(frames: [(product.image, [:])], metadata: product.metadata, format: output, fileProperties: [:],
                                        imageOptions: options, outputSize: CGSize(width: product.image.width, height: product.image.height),
                                        losslessSource: nil, delays: [0], loopCount: 0, orientation: 1, dpi: product.dpi)

        let manager = FileManager.default
        let dates = general.keepFileDates ? Self.dates(of: url) : [:]
        let folder = destination.deletingLastPathComponent()
        let staging = try? manager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder, create: true)
        defer { if let staging = staging { try? manager.removeItem(at: staging) } }
        let name = "\(UUID().uuidString).\(format.fileExtension)"
        let temp = staging?.appendingPathComponent(name) ?? folder.appendingPathComponent(".namiannotate-\(name)")
        defer { try? manager.removeItem(at: temp) }
        try autoreleasepool { try job.write(rendered, to: temp) }
        // The original may have been moved to this name while the copy was being made.
        guard !isOriginal(destination) else { throw EditedImageError.wouldReplaceOriginal }
        var there = stat()
        if lstat(destination.path, &there) == 0 {
            _ = try manager.replaceItemAt(destination, withItemAt: temp)
        } else if renamex_np(temp.path, destination.path, UInt32(RENAME_EXCL)) != 0 {
            try manager.moveItem(at: temp, to: destination)
        }
        if dates.isEmpty {
            // Replacing a file keeps the creation date of the one that was there: it is the same copy, made again.
            try? manager.setAttributes([.modificationDate: Date()], ofItemAtPath: destination.path)
        } else {
            try? manager.setAttributes(dates, ofItemAtPath: destination.path)
        }
    }

    /// The place is the one of the original: its path, whatever its spelling, or a link or an alias to it.
    public func isOriginal(_ destination: URL) -> Bool {
        if NameKey(destination) == NameKey(url) { return true }
        guard let original = FileIdentity.following(url.path) else { return false }
        if FileIdentity.following(destination.path) == original { return true }
        let values = try? destination.resourceValues(forKeys: [.isAliasFileKey, .isSymbolicLinkKey])
        guard values?.isAliasFile == true, values?.isSymbolicLink != true,
              let target = try? URL(resolvingAliasFileAt: destination, options: [.withoutUI, .withoutMounting]) else { return false }
        return FileIdentity.following(target.path) == original
    }

    private static func dates(of url: URL) -> [FileAttributeKey: Any] {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else { return [:] }
        return attributes.filter { $0.key == .creationDate || $0.key == .modificationDate }
    }

    /// The tags that tell the picture as it is now: straight, with its resolution.
    private static func setCommonTags(_ md: CGMutableImageMetadata, dpi: Double) {
        for path in ["exif:PixelXDimension", "exif:PixelYDimension", "tiff:ImageWidth", "tiff:ImageLength"] {
            CGImageMetadataRemoveTagWithPath(md, nil, path as CFString)
        }
        let tiff = kCGImagePropertyTIFFDictionary
        MetadataBlocks.set(md, dict: tiff, key: kCGImagePropertyTIFFOrientation, 1 as CFNumber)
        MetadataBlocks.set(md, dict: tiff, key: kCGImagePropertyTIFFXResolution, dpi as CFNumber)
        MetadataBlocks.set(md, dict: tiff, key: kCGImagePropertyTIFFYResolution, dpi as CFNumber)
        MetadataBlocks.set(md, dict: tiff, key: kCGImagePropertyTIFFResolutionUnit, 2 as CFNumber)
    }
}
