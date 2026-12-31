import Foundation
import CoreImage
import CoreGraphics
import ImageIO
import Accelerate

/// A whole number from a computed size: a value that is not finite becomes 0, the others stay inside
/// what an `Int` holds. A size comes from the numbers of a file or of a preset, and can be anything.
func safeInt(_ x: Double) -> Int { x.isFinite ? Int(min(max(x, -9e15), 9e15)) : 0 }
func safeInt(_ x: CGFloat) -> Int { safeInt(Double(x)) }

/// Frequently used color spaces. They are constants, not state.
enum ColorSpaces {
    static var sRGB: CGColorSpace { CGColorSpace(name: CGColorSpace.sRGB)! }
    static var linearSRGB: CGColorSpace { CGColorSpace(name: CGColorSpace.extendedLinearSRGB)! }
    static var displayP3: CGColorSpace { CGColorSpace(name: CGColorSpace.displayP3)! }
    static var adobeRGB: CGColorSpace { CGColorSpace(name: CGColorSpace.adobeRGB1998)! }
    static var gray: CGColorSpace { CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)! }

    /// Space in which the encoded values of an image are edited (tone tables, work on the pixels): the space the
    /// file has, so that the colors of a Display P3 photo are not squeezed into sRGB. Spaces that cannot be
    /// rendered to, grayscale and CMYK fall back to sRGB; linear, extended and HDR spaces to their display space.
    static func editing(for cs: CGColorSpace) -> CGColorSpace {
        guard cs.model == .rgb, cs.supportsOutput else { return sRGB }
        if CGColorSpaceUsesITUR_2100TF(cs) || CGColorSpaceUsesExtendedRange(cs) { return displayP3 }
        if let name = cs.name as String? {
            if name == CGColorSpace.linearSRGB as String || name == CGColorSpace.genericRGBLinear as String { return sRGB }
            if name == CGColorSpace.linearDisplayP3 as String { return displayP3 }
            if name == CGColorSpace.linearITUR_2020 as String { return CGColorSpace(name: CGColorSpace.itur_2020) ?? displayP3 }
        }
        return cs
    }

    static func isSRGB(_ cs: CGColorSpace) -> Bool { (cs.name as String?) == (CGColorSpace.sRGB as String) }

    static func named(_ key: String, path: String) throws -> CGColorSpace {
        switch key {
        case "sRGB": return sRGB
        case "displayP3": return displayP3
        case "adobeRGB": return adobeRGB
        case "genericGray": return gray
        default:
            // The pixels are written as RGB or gray: a profile of another kind, or one that cannot be
            // rendered to (CMYK, a scanner profile), is refused here, where the error names the file.
            let path = (path as NSString).expandingTildeInPath
            guard !path.isEmpty, let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                  let cs = CGColorSpace(iccData: data as CFData),
                  cs.model == .rgb || cs.model == .monochrome, cs.supportsOutput else {
                throw NamiConvertError.invalidProfile(path)
            }
            return cs
        }
    }
}

/// State of an image as it goes through the chain.
struct WorkingImage {
    var image: CIImage
    /// Metadata that will end up in the file (EXIF, IPTC, XMP).
    var metadata: CGMutableImageMetadata
    /// Color space of the original.
    var sourceColorSpace: CGColorSpace
    /// Color space chosen by an action (Convert or Assign a profile). It takes precedence over the output settings.
    var outputColorSpace: CGColorSpace?
    var renderingIntent: CGColorRenderingIntent = .defaultIntent
    var stripProfile = false
    /// Orientation still to be applied (1 = none).
    var orientation: CGImagePropertyOrientation
    var dpi: Double
    var bitsPerComponent = 8
    /// Size of the original, for the placeholders.
    var sourceSize: CGSize
    /// The frame an action has put around the picture. A text on it is centered on the band.
    var frame: FrameBands?

    var width: Int { safeInt(image.extent.width.rounded()) }
    var height: Int { safeInt(image.extent.height.rounded()) }
    var size: CGSize { image.extent.size }

    /// Space of the encoded values the actions work on: the one the file will have.
    var editingSpace: CGColorSpace { ColorSpaces.editing(for: outputColorSpace ?? sourceColorSpace) }
}

/// Thickness of a frame on each side, in pixels.
struct FrameBands: Equatable {
    var top: CGFloat
    var bottom: CGFloat
    var left: CGFloat
    var right: CGFloat

    func scaled(x: CGFloat, y: CGFloat) -> FrameBands {
        FrameBands(top: top * y, bottom: bottom * y, left: left * x, right: right * x)
    }
}

/// Largest images the module works on. The pixels of an image are in memory more than once (decoded, in the
/// working format, rendered, inside the encoder): beyond these sizes the Mac would run out of memory, so the
/// file is refused with an error it can show.
struct ImageLimits: Sendable {
    /// Pixels of a single image.
    var maxPixels: Double
    /// Bytes of the rendered frames of one file, kept in memory together until they are written.
    var maxFrameBytes: UInt64

    init(maxPixels: Double? = nil, maxFrameBytes: UInt64? = nil) {
        let physical = ProcessInfo.processInfo.physicalMemory
        self.maxPixels = maxPixels ?? Double(min(physical / 32, 1 << 30))
        self.maxFrameBytes = maxFrameBytes ?? physical / 4
    }

    /// Longest side of an image, whatever its area.
    static let maxSide: CGFloat = 1_000_000

    func check(width: CGFloat, height: CGFloat) throws {
        guard width.isFinite, height.isFinite, width <= ImageLimits.maxSide, height <= ImageLimits.maxSide,
              Double(width) * Double(height) <= maxPixels else {
            throw NamiConvertError.imageTooLarge
        }
    }
}

/// Tools shared by the actions. One instance per converter: no global state.
final class ImageToolkit {
    let context: CIContext
    let limits: ImageLimits
    /// Kinds of pixel that Core Image writes straight into a buffer, as found by `rendersDirectly`.
    var directFormats: [CIFormat.RawValue: Bool] = [:]
    let probeLock = NSLock()
    /// How vector files are drawn.
    let vector: VectorRasterizer
    /// The last drawings of the vector files the actions use (a watermark, a mask): a batch asks
    /// for the same one for every file.
    private var drawings: [(key: String, image: CGImage)] = []
    private let drawingsLock = NSLock()

    init(context: CIContext, limits: ImageLimits = ImageLimits(), vector: VectorRasterizer? = nil) {
        self.context = context; self.limits = limits; self.vector = vector ?? VectorImages.appKit
    }

    /// An image file an action lays over the picture. A vector file is drawn with this longest
    /// side, or at the size it states when `longestSide` is nil.
    func overlayImage(at url: URL, longestSide: Int?) -> CIImage? {
        guard VectorImages.handles(url) else { return CIImage(contentsOf: url) }
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0
        let key = "\(url.path)|\(longestSide ?? 0)|\(modified)"
        drawingsLock.lock()
        let known = drawings.first { $0.key == key }?.image
        drawingsLock.unlock()
        if let known = known { return CIImage(cgImage: known) }
        guard let drawn = VectorImages.draw(url, longestSide: longestSide, with: vector) else { return nil }
        drawingsLock.lock()
        drawings.append((key, drawn))
        if drawings.count > 4 { drawings.removeFirst() }
        drawingsLock.unlock()
        return CIImage(cgImage: drawn)
    }

    // MARK: Basic geometry

    /// Moves the origin to (0,0) and trims fractional edges.
    func normalized(_ image: CIImage) -> CIImage {
        let e = image.extent
        guard e.origin != .zero || e.width != e.width.rounded() || e.height != e.height.rounded() else { return image }
        let moved = image.transformed(by: CGAffineTransform(translationX: -e.origin.x, y: -e.origin.y))
        return moved.cropped(to: CGRect(x: 0, y: 0, width: max(1, e.width.rounded()), height: max(1, e.height.rounded())))
    }

    /// Applies a filter that reads beyond the edges (blurs, convolutions) without fading the borders.
    func filterKeepingExtent(_ image: CIImage, _ apply: (CIImage) -> CIImage) -> CIImage {
        let e = image.extent
        return apply(image.clampedToExtent()).cropped(to: e)
    }

    /// Runs an operation on the colors of an image and leaves its transparency as it is: the
    /// operation gets the colors opaque, and the alpha of the image is put back on its result.
    func onColors(_ image: CIImage, _ op: (CIImage) -> CIImage) -> CIImage {
        let rect = image.extent
        let opaque = image.applyingFilter("CIColorMatrix", parameters: [
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)])
        return op(opaque).cropped(to: rect).applyingFilter("CIBlendWithAlphaMask", parameters: [
            kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: image]).cropped(to: rect)
    }

    func solid(_ color: RGBAColor, _ rect: CGRect) -> CIImage {
        CIImage(color: ciColor(color)).cropped(to: rect)
    }

    func ciColor(_ c: RGBAColor) -> CIColor {
        CIColor(red: CGFloat(c.red), green: CGFloat(c.green), blue: CGFloat(c.blue), alpha: CGFloat(c.alpha), colorSpace: ColorSpaces.sRGB)
            ?? CIColor(red: CGFloat(c.red), green: CGFloat(c.green), blue: CGFloat(c.blue), alpha: CGFloat(c.alpha))
    }

    /// Runs an operation on encoded (non-linear) sRGB values, as classic image editors do.
    func inSRGBEncoding(_ image: CIImage, _ op: (CIImage) -> CIImage) -> CIImage {
        let encoded = image.applyingFilter("CILinearToSRGBToneCurve")
        return op(encoded).applyingFilter("CISRGBToneCurveToLinear")
    }

    /// Runs an operation on the encoded values of `space`: the numbers the file holds, whatever its profile.
    func inEncoding(_ image: CIImage, space: CGColorSpace, _ op: (CIImage) -> CIImage) -> CIImage {
        if ColorSpaces.isSRGB(space) { return inSRGBEncoding(image, op) }
        guard let encoded = image.matchedFromWorkingSpace(to: space),
              let result = op(encoded).matchedToWorkingSpace(from: space) else { return inSRGBEncoding(image, op) }
        return result
    }

    // MARK: Lookup tables (LUT)

    /// Applies three tables of 256 values (0...1) to the encoded values of `space`.
    func applyLUT(_ image: CIImage, red: [Float], green: [Float], blue: [Float], space: CGColorSpace) -> CIImage {
        precondition(red.count == green.count && green.count == blue.count && !red.isEmpty)
        var data = [Float]()
        data.reserveCapacity(red.count * 3)
        for i in 0..<red.count { data.append(red[i]); data.append(green[i]); data.append(blue[i]) }
        let bytes = data.withUnsafeBufferPointer { Data(buffer: $0) }
        guard let f = CIFilter(name: "CIColorCurves") else { return image }
        f.setValue(image, forKey: kCIInputImageKey)
        f.setValue(bytes, forKey: "inputCurvesData")
        f.setValue(CIVector(x: 0, y: 1), forKey: "inputCurvesDomain")
        f.setValue(space, forKey: "inputColorSpace")
        return f.outputImage ?? image
    }

    func applyLUT(_ image: CIImage, all: [Float], space: CGColorSpace) -> CIImage {
        applyLUT(image, red: all, green: all, blue: all, space: space)
    }

    /// Builds a table from a function on values 0...255.
    func lut(_ f: (Double) -> Double) -> [Float] {
        (0..<256).map { i in
            let v = f(Double(i))
            return v.isNaN ? 0 : Float(min(max(v, 0), 255) / 255)
        }
    }

    // MARK: Pixels on the CPU

    /// RGBA pixels, 8 bits, premultiplied alpha, in the color space they were read in.
    struct Pixels {
        var width: Int
        var height: Int
        var data: [UInt8]
        var space: CGColorSpace
        var rowBytes: Int { width * 4 }
    }

    /// RGBA pixels, 16 bits, premultiplied alpha, for the images that have more than 8 bits per channel.
    struct DeepPixels {
        var width: Int
        var height: Int
        var data: [UInt16]
        var space: CGColorSpace
        var rowBytes: Int { width * 8 }
    }

    /// Reads the pixels in sRGB, or in the space given.
    func pixels(_ image: CIImage, space: CGColorSpace? = nil) -> Pixels {
        let img = normalized(image)
        let cs = space ?? ColorSpaces.sRGB
        let w = max(1, safeInt(img.extent.width)), h = max(1, safeInt(img.extent.height))
        var data = [UInt8](repeating: 0, count: w * h * 4)
        data.withUnsafeMutableBytes { buf in
            context.render(img, toBitmap: buf.baseAddress!, rowBytes: w * 4,
                           bounds: CGRect(x: 0, y: 0, width: w, height: h), format: .RGBA8, colorSpace: cs)
        }
        return Pixels(width: w, height: h, data: data, space: cs)
    }

    func image(from p: Pixels) -> CIImage {
        CIImage(bitmapData: Data(p.data), bytesPerRow: p.rowBytes,
                size: CGSize(width: p.width, height: p.height), format: .RGBA8, colorSpace: p.space)
    }

    func deepPixels(_ image: CIImage, space: CGColorSpace) -> DeepPixels {
        let img = normalized(image)
        let w = max(1, safeInt(img.extent.width)), h = max(1, safeInt(img.extent.height))
        var data = [UInt16](repeating: 0, count: w * h * 4)
        data.withUnsafeMutableBytes { buf in
            context.render(img, toBitmap: buf.baseAddress!, rowBytes: w * 8,
                           bounds: CGRect(x: 0, y: 0, width: w, height: h), format: .RGBA16, colorSpace: space)
        }
        return DeepPixels(width: w, height: h, data: data, space: space)
    }

    func image(from p: DeepPixels) -> CIImage {
        CIImage(bitmapData: p.data.withUnsafeBufferPointer { Data(buffer: $0) }, bytesPerRow: p.rowBytes,
                size: CGSize(width: p.width, height: p.height), format: .RGBA16, colorSpace: p.space)
    }

    /// Replaces the pixels of `image` chosen by `mask` with those of `replacement`. The mask has one byte per
    /// pixel, rows from the top, 255 where the pixel is replaced. The other pixels are not touched: they keep
    /// their depth and their colors, whatever the color space. `image` has its origin in (0,0).
    func replacing(_ image: CIImage, with replacement: CIImage, where mask: [UInt8], width: Int, height: Int) -> CIImage {
        let m = CIImage(bitmapData: Data(mask), bytesPerRow: width, size: CGSize(width: width, height: height),
                        format: .R8, colorSpace: nil)
        return replacement.applyingFilter("CIBlendWithRedMask", parameters: [
            kCIInputBackgroundImageKey: image, kCIInputMaskImageKey: m]).cropped(to: image.extent)
    }

    /// R, G and B histograms (256 classes each).
    func histograms(_ p: Pixels) -> [[UInt]] {
        var r = [vImagePixelCount](repeating: 0, count: 256)
        var g = r, b = r, a = r
        var data = p.data
        data.withUnsafeMutableBytes { buf in
            var src = vImage_Buffer(data: buf.baseAddress!, height: vImagePixelCount(p.height),
                                    width: vImagePixelCount(p.width), rowBytes: p.rowBytes)
            r.withUnsafeMutableBufferPointer { rp in
                g.withUnsafeMutableBufferPointer { gp in
                    b.withUnsafeMutableBufferPointer { bp in
                        a.withUnsafeMutableBufferPointer { ap in
                            var ptrs: [UnsafeMutablePointer<vImagePixelCount>?] = [rp.baseAddress, gp.baseAddress, bp.baseAddress, ap.baseAddress]
                            _ = ptrs.withUnsafeMutableBufferPointer { pp in
                                vImageHistogramCalculation_ARGB8888(&src, pp.baseAddress!, vImage_Flags(kvImageNoFlags))
                            }
                        }
                    }
                }
            }
        }
        return [r.map { UInt($0) }, g.map { UInt($0) }, b.map { UInt($0) }]
    }

    // MARK: Resampling

    enum Resample: String { case lanczos, bicubic, bilinear, nearest }

    /// Brings the image to exactly `w`×`h` pixels.
    func resize(_ image: CIImage, width w: Int, height h: Int, filter: Resample, linearLight: Bool) -> CIImage {
        let src = normalized(image)
        let sw = src.extent.width, sh = src.extent.height
        guard w > 0, h > 0, sw > 0, sh > 0 else { return src }
        if safeInt(sw) == w && safeInt(sh) == h { return src }
        let sx = CGFloat(w) / sw, sy = CGFloat(h) / sh
        let target = CGRect(x: 0, y: 0, width: w, height: h)

        func scale(_ input: CIImage) -> CIImage {
            let clamped = input.clampedToExtent()
            var out: CIImage
            switch filter {
            case .nearest:
                out = clamped.samplingNearest().transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            case .bilinear:
                out = clamped.samplingLinear().transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            case .bicubic:
                out = clamped.applyingFilter("CIBicubicScaleTransform", parameters: [
                    kCIInputScaleKey: sy, kCIInputAspectRatioKey: sx / sy, "inputB": 0.0, "inputC": 0.75])
            case .lanczos:
                out = clamped.applyingFilter("CILanczosScaleTransform", parameters: [
                    kCIInputScaleKey: sy, kCIInputAspectRatioKey: sx / sy])
            }
            return out.cropped(to: target)
        }
        // Core Image already works in linear light. Without 'linear light' the encoded values are scaled, as classic image editors do.
        return linearLight ? scale(src) : inSRGBEncoding(src, scale).cropped(to: target)
    }

    // MARK: Drawn masks

    /// Grayscale mask (white = visible).
    func shapeMask(width w: Int, height h: Int, draw: (CGContext) -> Void) -> CIImage? {
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setFillColor(gray: 1, alpha: 1)
        draw(ctx)
        return ctx.makeImage().map { CIImage(cgImage: $0) }
    }

    /// A picture inside a frame: `image` shows in the rectangle `inner` of `canvas`, `ground` around it.
    /// The line between the two fades over `softness` pixels, half on each side of it; the picture
    /// is continued with the colors of its edge for that.
    func framed(_ image: CIImage, inner: CGRect, ground: CIImage, canvas: CGRect, softness: Double) -> CIImage {
        guard !inner.isNull, inner.width >= 1, inner.height >= 1 else { return ground.cropped(to: canvas) }
        let white = RGBAColor.white, black = RGBAColor.black
        var mask = CIImage(color: ciColor(white)).cropped(to: inner).composited(over: CIImage(color: ciColor(black)))
        if softness > 0 { mask = mask.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: softness]) }
        return image.clampedToExtent().cropped(to: canvas).applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: ground, kCIInputMaskImageKey: mask.cropped(to: canvas)]).cropped(to: canvas)
    }

    /// The offset, in screen coordinates, that keeps an anchored object `x` and `y` away from the
    /// edges it is anchored to. In the middle there is no edge to keep away from.
    static func inset(_ anchor: String, x: CGFloat, y: CGFloat) -> CGSize {
        let key = anchor.lowercased()
        let dx = key.hasSuffix("right") ? -x : (key.hasSuffix("left") ? x : 0)
        let dy = key.hasPrefix("bottom") ? -y : (key.hasPrefix("top") ? y : 0)
        return CGSize(width: dx, height: dy)
    }

    /// Anchoring: origin (in Core Image coordinates, from the bottom left) of an object of size `item`
    /// inside `canvas`, with an offset in screen coordinates (y pointing down).
    func anchoredOrigin(_ anchor: String, item: CGSize, canvas: CGSize, dx: CGFloat = 0, dy: CGFloat = 0) -> CGPoint {
        let col: CGFloat, row: CGFloat
        switch anchor {
        case "topLeft": (col, row) = (0, 0)
        case "top": (col, row) = (0.5, 0)
        case "topRight": (col, row) = (1, 0)
        case "left": (col, row) = (0, 0.5)
        case "center": (col, row) = (0.5, 0.5)
        case "right": (col, row) = (1, 0.5)
        case "bottomLeft": (col, row) = (0, 1)
        case "bottom": (col, row) = (0.5, 1)
        default: (col, row) = (1, 1)
        }
        let xTop = (canvas.width - item.width) * col + dx
        let yTop = (canvas.height - item.height) * row + dy
        return CGPoint(x: xTop.rounded(), y: (canvas.height - item.height - yTop).rounded())
    }
}
