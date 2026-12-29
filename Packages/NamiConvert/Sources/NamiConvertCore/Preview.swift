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
        let src = try SourceImage(url: url, vector: kit.vector)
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
    public func resultPreview(of url: URL, recipe unchecked: Recipe, index: Int = 0, maxSide: Int?) throws -> PreviewImage {
        let recipe = unchecked.sanitized()
        let output = recipe.output
        let job = FileJob(kit: kit, recipe: recipe)
        let src = try SourceImage(url: url, vector: kit.vector)
        let format = OutputFormat.resolved(output.format, sourceType: src.typeIdentifier)
        var settings = output
        if !format.keepsOrientation { settings.autoOrient = true }
        return try autoreleasepool {
            var w = try src.working(frame: src.primaryIndex, output: settings)
            let file = FileContext(url: url, index: index, sourceSize: src.displaySize, metadata: src.metadata, batchDate: Date())
            let runner = ActionRunner(kit: kit, namer: FileNamer(counterStart: output.counterStart))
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
            guard let rendered = kit.context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: space) else {
                throw NamiConvertError.renderFailed
            }
            return PreviewImage(image: rendered, pixelSize: full.size)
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
