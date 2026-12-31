import Foundation
import CoreImage
import CoreGraphics
import ImageIO

/// Runs the chain of actions on an image.
final class ActionRunner {
    let kit: ImageToolkit
    let namer: FileNamer
    /// Asked before every step: the chain then ends with `NamiConvertError.cancelled`.
    var isCancelled: (() -> Bool)?

    init(kit: ImageToolkit, namer: FileNamer) { self.kit = kit; self.namer = namer }

    func run(_ steps: [ActionStep], on w: inout WorkingImage, file: FileContext) throws {
        // Core Image is lazy: the size is checked before anything is decoded, and again after every step.
        try kit.limits.check(width: w.image.extent.width, height: w.image.extent.height)
        for step in steps where step.isEnabled {
            if isCancelled?() == true { throw NamiConvertError.cancelled }
            let before = w.image.extent
            if try extra(step, &w, file: file) {
                // handled
            } else {
                switch step.kind.category {
                case .geometry: try geometry(step, &w)
                case .color: try color(step, &w)
                case .adjustments: try adjust(step, &w)
                case .filters: try filter(step, &w)
                case .overlays: try overlay(step, &w, file: file)
                case .metadata: try metadata(step, &w)
                }
            }
            // A filter without borders (for example a matrix with an offset) must not let the canvas grow without end.
            if w.image.extent.isInfinite { w.image = w.image.cropped(to: before) }
            let e = w.image.extent
            guard !e.isNull, !e.isEmpty, !e.isInfinite else { throw NamiConvertError.emptyResult }
            try kit.limits.check(width: e.width, height: e.height)
            w.image = kit.normalized(w.image)
            guard w.width >= 1, w.height >= 1 else { throw NamiConvertError.emptyResult }
            keepFrame(of: &w, after: step.kind, before: before.size)
        }
    }
}

extension ActionRunner {
    /// The frame around the picture follows a resize. An action that changes the edges of the
    /// picture leaves none: what was a frame is a part of the picture from there on.
    private func keepFrame(of w: inout WorkingImage, after kind: ActionKind, before: CGSize) {
        guard let frame = w.frame else { return }
        switch kind {
        case .addBorder, .blurredFrame:
            break
        case .resize, .setResolution:
            guard before.width > 0, before.height > 0 else { return }
            w.frame = frame.scaled(x: w.size.width / before.width, y: w.size.height / before.height)
        default:
            if kind.category == .geometry { w.frame = nil }
        }
    }
}

/// A source file opened with ImageIO.
struct SourceImage {
    let url: URL
    let source: CGImageSource
    let typeIdentifier: String?
    /// Frames or pages of the file. A file that holds one picture in several sizes counts as one.
    let frameCount: Int
    /// The frame that stands for the file.
    let primaryIndex: Int
    let properties: [CFString: Any]
    let metadata: CGImageMetadata?
    let orientation: CGImagePropertyOrientation
    let pixelSize: CGSize
    let dpi: Double
    /// Bits per channel of the original.
    let bitDepth: Int
    /// The pixels of the main frame, when they are kept in memory (see `holdingPixels`).
    private(set) var held: Held?

    /// Opens a file. A vector original is drawn first, with `vector` or with AppKit, and opened as
    /// the PNG of that drawing: sRGB, longest side of `VectorImages.inputLongestSide`, transparency kept.
    init(url: URL, vector: VectorRasterizer? = nil) throws {
        let opened: CGImageSource?
        if VectorImages.handles(url) {
            let drawing = VectorImages.draw(url, longestSide: VectorImages.inputLongestSide, with: vector ?? VectorImages.appKit)
            opened = drawing.flatMap(VectorImages.png).flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }
        } else {
            opened = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        }
        guard let src = opened else { throw NamiConvertError.unreadableImage }
        let type = CGImageSourceGetType(src) as String?
        if let t = type, unsupportedSourceTypes.contains(t) {
            throw NamiConvertError.inputNotSupported(t == "com.microsoft.cur" ? "CUR" : "ICO")
        }
        let count = CGImageSourceGetCount(src)
        guard count > 0 else { throw NamiConvertError.unreadableImage }
        self.url = url
        source = src
        typeIdentifier = type

        func frame(_ i: Int) -> [CFString: Any] { (CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any]) ?? [:] }
        func number(_ p: [CFString: Any], _ key: CFString) -> Double {
            let v = (p[key] as? NSNumber)?.doubleValue ?? 0
            return v.isFinite ? v : 0
        }
        if type == "com.apple.icns" {
            // An icon file holds the same picture in several sizes: the largest one is the image.
            var best = 0, bestArea = -1.0
            for i in 0..<count {
                let p = frame(i)
                let area = number(p, kCGImagePropertyPixelWidth) * number(p, kCGImagePropertyPixelHeight)
                if area > bestArea { bestArea = area; best = i }
            }
            primaryIndex = best
            frameCount = 1
        } else {
            primaryIndex = min(max(CGImageSourceGetPrimaryImageIndex(src), 0), count - 1)
            frameCount = count
        }
        let props = frame(primaryIndex)
        properties = props
        metadata = CGImageSourceCopyMetadataAtIndex(src, primaryIndex, nil)
        let o = (props[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        orientation = CGImagePropertyOrientation(rawValue: o) ?? .up
        pixelSize = CGSize(width: number(props, kCGImagePropertyPixelWidth), height: number(props, kCGImagePropertyPixelHeight))
        // A resolution that makes no sense (zero, negative, absurd) is not a resolution: 72 is the usual default.
        let d = number(props, kCGImagePropertyDPIWidth)
        dpi = d >= 1 && d <= 100_000 ? d : 72
        bitDepth = (props[kCGImagePropertyDepth] as? NSNumber)?.intValue ?? 8
    }

    /// Size as the viewer sees it (orientation applied).
    var displaySize: CGSize {
        orientation.rawValue >= 5 ? CGSize(width: pixelSize.height, height: pixelSize.width) : pixelSize
    }

    func frameProperties(_ i: Int) -> [CFString: Any] {
        (CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]) ?? [:]
    }

    /// The pixels of the main frame in memory, with the space and the depth the file declares.
    struct Held {
        let image: CIImage
        let space: CGColorSpace
        let bits: Int
        let bytes: UInt64
    }

    /// Memory the pixels of a picture of this size take when they are held, in bytes.
    static func heldBytes(_ size: CGSize) -> Double { Double(size.width) * Double(size.height) * 8 }

    /// A frame as ImageIO gives it: its pixels are decoded when they are needed.
    private func frameImage(_ i: Int) throws -> CGImage {
        guard let cg = CGImageSourceCreateImageAtIndex(source, i, [kCGImageSourceShouldCacheImmediately: false] as CFDictionary) else {
            throw NamiConvertError.unreadableImage
        }
        return cg
    }

    /// The same file with its main frame decoded once and held in memory. The pixels are the ones a chain reads
    /// from the file, in the space and in the 16-bit floats Core Image works in. A copy of what ImageIO decodes
    /// would not do: Core Image enlarges the chroma of a JPEG, a HEIC or an AVIF in a way of its own.
    func holdingPixels(_ kit: ImageToolkit) throws -> SourceImage {
        try kit.limits.check(width: pixelSize.width, height: pixelSize.height)
        let cg = try frameImage(primaryIndex), image = CIImage(cgImage: cg), space = ColorSpaces.linearSRGB
        let row = cg.width * 8, count = row * cg.height
        guard let pixels = calloc(cg.height, row) else { throw NamiConvertError.imageTooLarge }
        kit.context.render(image, toBitmap: pixels, rowBytes: row, bounds: image.extent, format: .RGBAh, colorSpace: space)
        let data = Data(bytesNoCopy: pixels, count: count, deallocator: .free)
        var copy = self
        copy.held = Held(image: CIImage(bitmapData: data, bytesPerRow: row, size: image.extent.size, format: .RGBAh, colorSpace: space),
                         space: cg.colorSpace ?? ColorSpaces.sRGB, bits: cg.bitsPerComponent, bytes: UInt64(count))
        return copy
    }

    func working(frame i: Int, output: OutputSettings) throws -> WorkingImage {
        var image: CIImage
        let cs: CGColorSpace, bits: Int
        if i == primaryIndex, let held = held {
            image = held.image; cs = held.space; bits = held.bits
        } else {
            let cg = try frameImage(i)
            image = CIImage(cgImage: cg); cs = cg.colorSpace ?? ColorSpaces.sRGB; bits = cg.bitsPerComponent
        }
        // A page of a TIFF has an orientation and a resolution of its own. The frames of an
        // animation follow the first one, unless they say otherwise.
        let own = i == primaryIndex ? properties : frameProperties(i)
        var orient = orientation
        if let o = (own[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value {
            orient = CGImagePropertyOrientation(rawValue: o) ?? .up
        } else if typeIdentifier == "public.tiff" {
            orient = .up
        }
        var resolution = dpi
        if let d = (own[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue, d.isFinite, d >= 1, d <= 100_000 { resolution = d }
        if output.autoOrient && orient != .up {
            image = image.oriented(orient)
            orient = .up
        }
        let e = image.extent
        image = image.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
        let md = metadata.flatMap { CGImageMetadataCreateMutableCopy($0) } ?? CGImageMetadataCreateMutable()
        MetadataBlocks.apply(output.metadata, to: md)
        return WorkingImage(image: image, metadata: md, sourceColorSpace: cs, orientation: orient,
                            dpi: resolution, bitsPerComponent: bits > 8 ? 16 : 8, sourceSize: displaySize)
    }
}

/// Reads, processes and writes a single file.
struct FileJob {
    let kit: ImageToolkit
    let recipe: Recipe
    /// Threads the JPEG XL encoder may use for this file.
    let encoderThreads: Int

    init(kit: ImageToolkit, recipe: Recipe, encoderThreads: Int = 2) {
        self.kit = kit
        self.recipe = recipe.sanitized()
        self.encoderThreads = max(1, encoderThreads)
    }

    struct Rendered {
        var frames: [(CGImage, [CFString: Any])]
        var metadata: CGMutableImageMetadata
        var format: OutputFormat
        var fileProperties: [CFString: Any]
        var imageOptions: [CFString: Any]
        var outputSize: CGSize
        /// Lossless path: the original is copied and only its metadata change.
        var losslessSource: CGImageSource?
        /// For the formats written by a library: frame durations, repetitions, orientation and resolution.
        var delays: [Double] = []
        var loopCount = 0
        var orientation: UInt32 = 1
        var dpi = 0.0
    }

    var output: OutputSettings { recipe.output }

    /// The work can be done without touching the pixels.
    func canStayLossless(_ src: SourceImage, format: OutputFormat) -> Bool {
        let steps = recipe.steps.filter(\.isEnabled)
        guard steps.contains(where: { $0.kind == .losslessRotate }) else { return false }
        guard steps.allSatisfy({ s in
            s.kind == .losslessRotate || s.kind.isMetadataOnly || (s.kind == .setResolution && !s.bool("keepPrintSize"))
        }) else { return false }
        // PNG is left out: ImageIO does not change the orientation of a PNG that already has one,
        // and turning its pixels loses nothing.
        guard let t = src.typeIdentifier, t == format.typeIdentifier, [.jpeg, .tiff].contains(format.appleTwin) else { return false }
        guard src.frameCount == 1, output.colorProfile != .remove else { return false }
        if steps.contains(where: { $0.kind == .removeMetadata && $0.bool("colorProfile") }) { return false }
        // When the original does not have the profile asked for already, its pixels need a conversion.
        let name = (src.properties[kCGImagePropertyProfileName] as? String) ?? "sRGB"
        switch output.colorProfile {
        case .keep, .remove: return true
        case .convertToSRGB: return name.contains("sRGB")
        case .displayP3: return name.contains("Display P3")
        case .adobeRGB: return name.contains("Adobe RGB")
        case .gray, .file: return false
        }
    }

    /// Part of the work on a file that is over when its pixels are ready; the rest is the encoding.
    static let renderShare = 0.6

    /// Reads the file and runs the chain. `progress` gets the part done, from 0 to 1, after each frame.
    func process(_ src: SourceImage, file: FileContext, progress: ((Double) -> Void)? = nil) throws -> Rendered {
        let format = OutputFormat.resolved(output.format, sourceType: src.typeIdentifier)
        guard format.isWritable, format.typeIdentifier != nil else {
            throw NamiConvertError.formatNotAvailable(format.displayName)
        }
        let runner = ActionRunner(kit: kit, namer: FileNamer(counterStart: output.counterStart))

        if canStayLossless(src, format: format) {
            var w = try src.working(frame: src.primaryIndex, output: { var o = output; o.autoOrient = false; return o }())
            var orient = src.orientation.rawValue
            for step in recipe.steps where step.isEnabled {
                if step.kind == .losslessRotate {
                    orient = OrientationMath.compose(orient, then: OrientationMath.code(forTransform: step.text("transform")))
                } else {
                    try runner.metadata(step, &w)
                }
            }
            setCommonTags(w.metadata, orientation: orient, dpi: w.dpi)
            let size = orient >= 5 ? CGSize(width: src.pixelSize.height, height: src.pixelSize.width) : src.pixelSize
            return Rendered(frames: [], metadata: w.metadata, format: format, fileProperties: [:], imageOptions: [:],
                            outputSize: size, losslessSource: src.source)
        }

        let multi = output.keepAnimation && src.frameCount > 1 && format.supportsMultipleFrames
        let indices = multi ? Array(0..<src.frameCount) : [src.primaryIndex]
        // A format that does not store the orientation gets the pixels straightened, whatever the setting.
        // So do the frames of an animation and the pages of a TIFF, which share the tags of the first one.
        var settings = output
        if !format.keepsOrientation || multi { settings.autoOrient = true }
        // An animation has one canvas, one color space and one kind of pixel: those of its first frame.
        // The pages of a TIFF are images of their own.
        let sharedCanvas = multi && format != .tiff

        var raws: [RawFrame] = []
        var plans: [RenderPlan] = []
        var delays: [Double] = []
        var firstMetadata: CGMutableImageMetadata?
        var canvas = CGSize.zero
        var dpi = src.dpi
        var orientation: UInt32 = 1
        var frameBytes: UInt64 = 0
        for (n, i) in indices.enumerated() {
            try autoreleasepool {
                var w = try src.working(frame: i, output: settings)
                try runner.run(recipe.steps, on: &w, file: file)
                if n == 0 {
                    if let side = format.maxPixelSide, max(w.width, w.height) > side {
                        throw NamiConvertError.sideTooLong(format.fileKind, side)
                    }
                    if let area = format.maxPixelArea, (w.width + 1) / 2 * 2 * ((w.height + 1) / 2 * 2) > area {
                        throw NamiConvertError.tooManyPixels(format.displayName, area / 1_000_000)
                    }
                    firstMetadata = w.metadata
                    canvas = CGSize(width: w.width, height: w.height)
                    dpi = w.dpi
                    orientation = w.orientation.rawValue
                } else if sharedCanvas, w.width != safeInt(canvas.width) || w.height != safeInt(canvas.height) {
                    w.image = fitted(w.image, to: canvas)
                }
                let plan = sharedCanvas && !plans.isEmpty ? plans[0] : try self.plan(for: w, format: format)
                let raw = try renderRaw(w, format: format, plan: plan)
                // The frames stay in memory together until the file is written.
                frameBytes += UInt64(raw.byteCount)
                if n > 0, frameBytes > kit.limits.maxFrameBytes { throw NamiConvertError.imageTooLarge }
                raws.append(raw)
                plans.append(plan)
                delays.append(frameDelay(src.frameProperties(i)))
            }
            progress?(Double(n + 1) / Double(indices.count))
        }

        // Transparency is decided once for an animation: every frame has an alpha channel, or none has.
        let allOpaque = raws.allSatisfy(\.isOpaque)
        var frames: [(CGImage, [CFString: Any])] = []
        for (n, raw) in raws.enumerated() {
            let cg = try raw.makeImage(space: plans[n].label, opaque: sharedCanvas ? allOpaque : raw.isOpaque)
            var props: [CFString: Any] = format == .gif
                ? [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delays[n], kCGImagePropertyGIFUnclampedDelayTime: delays[n]]] : [:]
            if format == .tiff && n > 0 { props.merge(output.formats.imageProperties(for: .tiff)) { a, _ in a } }
            frames.append((cg, props))
        }

        let md = firstMetadata ?? CGImageMetadataCreateMutable()
        setCommonTags(md, orientation: orientation, dpi: dpi)
        var options = output.formats.imageProperties(for: format)
        options[kCGImagePropertyDPIWidth] = dpi
        options[kCGImagePropertyDPIHeight] = dpi
        // TIFF and HEIC take the orientation from here, not from the metadata.
        options[kCGImagePropertyOrientation] = orientation
        var fileProps: [CFString: Any] = [:]
        let loops = GIFSettings.loops(sourceLoopCount(src) ?? output.formats.gif.loopCount)
        if format == .gif {
            fileProps[kCGImagePropertyGIFDictionary] = [kCGImagePropertyGIFLoopCount: loops]
        }
        return Rendered(frames: frames, metadata: md, format: format, fileProperties: fileProps, imageOptions: options,
                        outputSize: canvas, losslessSource: nil, delays: delays, loopCount: loops, orientation: orientation, dpi: dpi)
    }

    /// A frame of another size on the canvas of the animation: reduced when it is larger, never enlarged,
    /// centered on a transparent ground. The proportions of the frame stay as they are.
    private func fitted(_ image: CIImage, to canvas: CGSize) -> CIImage {
        var out = kit.normalized(image)
        let W = out.extent.width, H = out.extent.height
        let k = min(1, canvas.width / W, canvas.height / H)
        if k < 1 {
            out = kit.resize(out, width: min(safeInt(canvas.width), max(1, safeInt((W * k).rounded()))),
                             height: min(safeInt(canvas.height), max(1, safeInt((H * k).rounded()))),
                             filter: .lanczos, linearLight: true)
        }
        let x = ((canvas.width - out.extent.width) / 2).rounded(.down)
        let y = ((canvas.height - out.extent.height) / 2).rounded(.down)
        let rect = CGRect(origin: .zero, size: canvas)
        return out.transformed(by: CGAffineTransform(translationX: x, y: y))
            .composited(over: kit.solid(.clear, rect)).cropped(to: rect)
    }

    /// Duration of a frame of the original (GIF, WebP, animated PNG or HEIC sequence), or the default one.
    private func frameDelay(_ p: [CFString: Any]) -> Double {
        let fallback = output.formats.gif.defaultFrameDelay
        let pairs: [(CFString, CFString, CFString)] = [
            (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
            (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime),
            (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime),
            (kCGImagePropertyHEICSDictionary, kCGImagePropertyHEICSUnclampedDelayTime, kCGImagePropertyHEICSDelayTime)
        ]
        for (dict, unclamped, clamped) in pairs {
            guard let d = p[dict] as? [CFString: Any] else { continue }
            if let v = (d[unclamped] as? NSNumber)?.doubleValue ?? (d[clamped] as? NSNumber)?.doubleValue, v > 0 {
                return GIFSettings.delay(v, fallback: fallback)
            }
        }
        return fallback
    }

    /// Repetitions stated by the animated original.
    private func sourceLoopCount(_ src: SourceImage) -> Int? {
        let file = (CGImageSourceCopyProperties(src.source, nil) as? [CFString: Any]) ?? [:]
        for (dict, key) in [(kCGImagePropertyGIFDictionary, kCGImagePropertyGIFLoopCount),
                            (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPLoopCount),
                            (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGLoopCount),
                            (kCGImagePropertyHEICSDictionary, kCGImagePropertyHEICSLoopCount)] {
            for props in [file, src.properties] {
                if let v = ((props[dict] as? [CFString: Any])?[key] as? NSNumber)?.intValue { return v }
            }
        }
        return nil
    }

    private func setCommonTags(_ md: CGMutableImageMetadata, orientation: UInt32, dpi: Double) {
        // ImageIO rewrites the dimensions; orientation and resolution are set here.
        for p in ["exif:PixelXDimension", "exif:PixelYDimension", "tiff:ImageWidth", "tiff:ImageLength"] {
            CGImageMetadataRemoveTagWithPath(md, nil, p as CFString)
        }
        CGImageMetadataSetValueMatchingImageProperty(md, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFOrientation, orientation as CFNumber)
        CGImageMetadataSetValueMatchingImageProperty(md, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFXResolution, dpi as CFNumber)
        CGImageMetadataSetValueMatchingImageProperty(md, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFYResolution, dpi as CFNumber)
        CGImageMetadataSetValueMatchingImageProperty(md, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFResolutionUnit, 2 as CFNumber)
    }

    // MARK: Rendering

    /// How a frame becomes pixels: color space, depth and kind of pixel.
    func plan(for w: WorkingImage, format: OutputFormat) throws -> RenderPlan {
        let strip = (w.stripProfile || output.colorProfile == .remove) && w.outputColorSpace == nil
        // The profile an action asks for comes before the one of the settings.
        let asked = try w.outputColorSpace ?? (strip ? nil : output.chosenColorSpace())
        var intent = w.renderingIntent
        if w.outputColorSpace == nil, output.colorProfile == .file { intent = output.renderingIntent.coreGraphics }
        var target: CGColorSpace
        if let cs = asked {
            target = cs
        } else if strip {
            // A file without a profile is read as sRGB: the colors are converted to it. A gray image stays gray.
            target = w.sourceColorSpace.model == .monochrome ? ColorSpaces.gray : ColorSpaces.sRGB
        } else {
            target = w.sourceColorSpace
        }
        // The pixels are written as RGB or gray, in a space that can be rendered to.
        if !(target.model == .rgb || target.model == .monochrome) || !target.supportsOutput { target = ColorSpaces.sRGB }
        var gray = target.model == .monochrome
        var lightOnly = false
        if gray && !format.writesGray {
            // The gray asked with a profile is kept in a format written as RGB.
            lightOnly = asked?.model == .monochrome
            target = ColorSpaces.sRGB
            gray = false
        }
        let deep = w.bitsPerComponent > 8 && format.writesSixteenBits
        let label = strip ? (gray ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB()) : target
        return RenderPlan(space: target, label: label, deep: deep, gray: gray, intent: intent, lightOnly: lightOnly)
    }

    /// Renders the working image into a buffer of the module. Transparency is looked for in the pixels,
    /// so that an image without any is written without an alpha channel.
    func renderRaw(_ w: WorkingImage, format: OutputFormat, plan: RenderPlan) throws -> RawFrame {
        var image = kit.normalized(w.image)
        let rect = image.extent
        if plan.lightOnly {
            // The light of each color, with the weights of Rec. 709 on linear values.
            let light = CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0)
            image = image.applyingFilter("CIColorMatrix", parameters: ["inputRVector": light, "inputGVector": light, "inputBVector": light])
                .cropped(to: rect)
        }
        let flattened = !format.supportsAlpha
        if flattened {
            // The ground of a format without transparency is opaque, whatever alpha the color has.
            var ground = output.flattenColor
            ground.alpha = 1
            image = image.composited(over: kit.solid(ground, rect)).cropped(to: rect)
        }
        let width = safeInt(rect.width), height = safeInt(rect.height)
        let frame = try RawFrame(width: width, height: height, channels: plan.gray ? (flattened ? 1 : 2) : 4, deep: plan.deep)
        var knownOpaque = flattened
        var drawn = false
        if plan.intent != .defaultIntent && !plan.gray {
            // A conversion with a chosen rendering intent goes through Core Graphics, straight into the buffer.
            let info = CGImageAlphaInfo.premultipliedLast.rawValue | (plan.deep ? CGBitmapInfo.byteOrder16Little.rawValue : 0)
            if let wide = kit.context.createCGImage(image, from: rect, format: .RGBAh, colorSpace: ColorSpaces.linearSRGB),
               let ctx = CGContext(data: frame.bytes, width: width, height: height, bitsPerComponent: plan.deep ? 16 : 8,
                                   bytesPerRow: frame.rowBytes, space: plan.space, bitmapInfo: info) {
                ctx.setRenderingIntent(plan.intent)
                ctx.setBlendMode(.copy)
                ctx.draw(wide, in: CGRect(x: 0, y: 0, width: width, height: height))
                drawn = true
            }
        }
        if !drawn, try kit.render(image, from: rect, into: frame, space: plan.space) { knownOpaque = true }
        frame.isOpaque = knownOpaque || frame.scanOpaque()
        return frame
    }

    /// Turns the working image into pixels ready for the format.
    func render(_ w: WorkingImage, format: OutputFormat) throws -> CGImage {
        let plan = try self.plan(for: w, format: format)
        let raw = try renderRaw(w, format: format, plan: plan)
        return try raw.makeImage(space: plan.label, opaque: raw.isOpaque)
    }

    // MARK: Writing

    /// Writes the result to `url`.
    func write(_ r: Rendered, to url: URL) throws {
        guard let uti = r.format.typeIdentifier else { throw NamiConvertError.writeFailed }
        if r.format.isWrittenByLibrary && r.losslessSource == nil {
            let input = EncoderInput(frames: r.frames.map(\.0), delays: r.delays, loopCount: r.loopCount,
                                     metadata: r.metadata, orientation: r.orientation, dpi: r.dpi)
            let data: Data
            switch r.format {
            case .webp: data = try WebPEncoder.encode(input, settings: output.formats.webp)
            case .jpegXL: data = try JXLEncoder.encode(input, settings: output.formats.jpegXL, threads: encoderThreads)
            default: data = try LibraryEncoder.encode(input, format: r.format, settings: output.formats, threads: encoderThreads)
            }
            guard !data.isEmpty else { throw NamiConvertError.writeFailed }
            try data.write(to: url)
            return
        }
        if let src = r.losslessSource {
            guard let dest = CGImageDestinationCreateWithURL(url as CFURL, uti as CFString, 1, nil) else { throw NamiConvertError.writeFailed }
            let opts: [CFString: Any] = [kCGImageDestinationMetadata: r.metadata, kCGImageDestinationMergeMetadata: false]
            var err: Unmanaged<CFError>?
            guard CGImageDestinationCopyImageSource(dest, src, opts as CFDictionary, &err) else { throw NamiConvertError.writeFailed }
            try Self.checkWritten(url)
            return
        }
        guard !r.frames.isEmpty,
              let dest = CGImageDestinationCreateWithURL(url as CFURL, uti as CFString, r.frames.count, nil) else {
            throw NamiConvertError.writeFailed
        }
        if !r.fileProperties.isEmpty { CGImageDestinationSetProperties(dest, r.fileProperties as CFDictionary) }
        for (i, frame) in r.frames.enumerated() {
            if i == 0 && r.format != .gif {
                let opts = r.imageOptions.merging(frame.1) { a, _ in a }
                CGImageDestinationAddImageAndMetadata(dest, frame.0, r.metadata, opts as CFDictionary)
            } else {
                let opts = r.imageOptions.merging(frame.1) { _, b in b }
                CGImageDestinationAddImage(dest, frame.0, opts as CFDictionary)
            }
        }
        guard CGImageDestinationFinalize(dest) else { throw NamiConvertError.writeFailed }
        try Self.checkWritten(url)
    }

    /// An empty file counts as an error, whatever wrote it.
    private static func checkWritten(_ url: URL) throws {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if size == 0 { throw NamiConvertError.writeFailed }
    }
}
