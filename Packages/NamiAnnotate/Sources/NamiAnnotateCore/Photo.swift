import Foundation
import CoreGraphics
import Accelerate

/// A bitmap to draw on a part of the picture, in the units of the marks: shares of the longest side,
/// from the top left corner.
struct Canvas {
    let context: CGContext
    /// The part of the picture it covers: whole pixels.
    let region: CGRect
    /// Pixels for a unit.
    let scale: CGFloat

    /// The smallest whole rectangle of pixels around `area`.
    init?(around area: CGRect, scale: CGFloat, space: CGColorSpace) {
        guard !area.isNull, scale > 0 else { return nil }
        let x0 = (area.minX * scale).rounded(.down), y0 = (area.minY * scale).rounded(.down)
        let w = (area.maxX * scale).rounded(.up) - x0, h = (area.maxY * scale).rounded(.up) - y0
        guard w >= 1, h >= 1, w < 40_000, h < 40_000 else { return nil }
        self.init(region: CGRect(x: x0 / scale, y: y0 / scale, width: w / scale, height: h / scale), width: Int(w), height: Int(h), space: space)
    }

    /// `region` spread exactly over this many pixels.
    init?(region: CGRect, width: Int, height: Int, space: CGColorSpace, deep: Bool = false, data: UnsafeMutableRawPointer? = nil, row: Int = 0) {
        let info = deep ? CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            : CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let c = CGContext(data: data, width: width, height: height, bitsPerComponent: deep ? 32 : 8, bytesPerRow: row, space: space, bitmapInfo: info) else { return nil }
        self.init(context: c, region: region, width: CGFloat(width), height: CGFloat(height))
    }

    /// A context with one unit for each pixel and its origin at the bottom left.
    init(context: CGContext, region: CGRect, width: CGFloat, height: CGFloat) {
        self.context = context; self.region = region
        scale = width / region.width
        context.translateBy(x: 0, y: height)
        context.scaleBy(x: width / region.width, y: -height / region.height)
        context.translateBy(x: -region.minX, y: -region.minY)
        context.setShouldSmoothFonts(false)
        context.setAllowsFontSubpixelPositioning(true)
        context.setShouldSubpixelPositionFonts(true)
        context.setShouldSubpixelQuantizeFonts(false)
        context.interpolationQuality = .high
    }
}

extension CGContext {
    /// An image in a context whose y goes down.
    func put(_ image: CGImage, in rect: CGRect) {
        saveGState()
        translateBy(x: 0, y: rect.minY + rect.maxY)
        scaleBy(x: 1, y: -1)
        draw(image, in: rect)
        restoreGState()
    }
}

/// An image with its halves, so that drawing it small does not cost as much as drawing it whole.
public final class Pyramid: @unchecked Sendable {
    public let levels: [CGImage]
    public var image: CGImage { levels[0] }
    public let hasAlpha: Bool
    /// A color space that can be drawn in: the one of the image, or sRGB.
    public let space: CGColorSpace

    /// `halves` is off where the image is only drawn whole, and `deep` keeps 16 bits in the smaller copies.
    public init(_ image: CGImage, halves: Bool = true, deep: Bool = false) {
        switch image.alphaInfo {
        case .none, .noneSkipLast, .noneSkipFirst: hasAlpha = false
        default: hasAlpha = true
        }
        let own = image.colorSpace
        space = own.map { $0.model == .rgb && $0.supportsOutput && !CGColorSpaceUsesExtendedRange($0) } == true ? own! : Ink.space
        var list = [image], last = image
        while halves, max(last.width, last.height) > 600, let next = Self.half(last, space: space, hasAlpha: hasAlpha, deep: deep) {
            list.append(next)
            last = next
        }
        levels = list
    }

    private static func half(_ image: CGImage, space: CGColorSpace, hasAlpha: Bool, deep: Bool) -> CGImage? {
        let w = max(1, image.width / 2), h = max(1, image.height / 2)
        let info = deep ? (hasAlpha ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue | CGBitmapInfo.byteOrder16Little.rawValue
            : (hasAlpha ? CGImageAlphaInfo.premultipliedFirst : .noneSkipFirst).rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: deep ? 16 : 8, bytesPerRow: 0, space: space, bitmapInfo: info) else { return nil }
        c.interpolationQuality = .medium
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage()
    }

    /// The smallest level with at least this many pixels on its longest side.
    public func level(side: CGFloat) -> CGImage {
        levels.last { CGFloat(max($0.width, $0.height)) >= side } ?? levels[0]
    }
}

/// The picture under the marks.
public final class Photo: @unchecked Sendable {
    public let pyramid: Pyramid
    /// Its sides, as shares of the longest.
    public let frame: CGSize
    public var hasAlpha: Bool { pyramid.hasAlpha }
    public var space: CGColorSpace { pyramid.space }
    public let tones: Tones

    public init(_ image: CGImage) {
        pyramid = Pyramid(image)
        frame = Photo.frame(CGSize(width: image.width, height: image.height))
        tones = Tones(pyramid.levels.last!)
    }

    /// The pixels of a file, with the colors seen on the screen: what depends on them is then the same.
    init(file image: CGImage, tones: Tones, halves: Bool) {
        pyramid = Pyramid(image, halves: halves, deep: image.bitsPerComponent > 8)
        frame = Photo.frame(CGSize(width: image.width, height: image.height))
        self.tones = tones
    }

    public static func frame(_ size: CGSize) -> CGSize {
        let long = max(size.width, size.height, 1)
        return CGSize(width: size.width / long, height: size.height / long)
    }
}

/// The colors of a picture seen from afar.
public struct Tones: Sendable {
    private let width: Int
    private let height: Int
    private let pixels: [Ink]
    private static let side = 64

    init(_ image: CGImage) {
        let k = CGFloat(Self.side) / CGFloat(max(image.width, image.height, 1))
        let w = max(1, Int(CGFloat(image.width) * k)), h = max(1, Int(CGFloat(image.height) * k))
        width = w; height = h
        var bytes = [UInt8](repeating: 255, count: w * h * 4)
        bytes.withUnsafeMutableBytes { p in
            guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: Ink.space,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
            c.setFillColor(.white)
            c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            c.interpolationQuality = .medium
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        pixels = (0..<w * h).map { Ink(red: bytes[$0 * 4], green: bytes[$0 * 4 + 1], blue: bytes[$0 * 4 + 2]) }
    }

    /// The color of a part of the picture.
    public func average(in area: CGRect) -> Ink {
        let k = CGFloat(max(width, height))
        func clip(_ v: CGFloat, _ top: Int) -> Int { Int(min(max(v, 0), CGFloat(top - 1))) }
        guard !area.isNull else { return .white }
        let x0 = clip(area.minX * k, width), x1 = clip(area.maxX * k, width), y0 = clip(area.minY * k, height), y1 = clip(area.maxY * k, height)
        var r = 0, g = 0, b = 0, n = 0
        for y in y0...max(y0, y1) {
            for x in x0...max(x0, x1) {
                let p = pixels[y * width + x]
                r += Int(p.red); g += Int(p.green); b += Int(p.blue); n += 1
            }
        }
        return Ink(red: UInt8(r / n), green: UInt8(g / n), blue: UInt8(b / n))
    }
}

// MARK: - Blur

enum Blur {
    /// Pixels a deviation takes at most: a wider blur works on a smaller copy.
    static let pixels: CGFloat = 4

    /// Pixels for a unit of the copy a blur works on. They go by steps, so that the same copy can serve twice.
    static func scale(sigma: CGFloat, target: CGFloat) -> CGFloat {
        guard sigma > 0 else { return target }
        return min(target, pow(2, (2 * log2(pixels / sigma)).rounded(.up) / 2))
    }

    private static func weights(_ sigma: CGFloat) -> [Float] {
        let r = max(1, Int((3 * sigma).rounded(.up)))
        let w = (-r...r).map { Float(exp(-Double($0 * $0) / Double(2 * sigma * sigma))) }, sum = w.reduce(0, +)
        return w.map { $0 / sum }
    }

    /// Pixels of a region at a scale.
    static func pixels(_ region: CGRect, _ scale: CGFloat) -> (width: Int, height: Int) {
        (max(1, Int((region.width * scale).rounded())), max(1, Int((region.height * scale).rounded())))
    }

    /// Draws with `paint` on `region` at `scale` and gives back the drawing, blurred.
    static func image(region: CGRect, scale: CGFloat, sigma: CGFloat, space: CGColorSpace, deep: Bool, paint: (Canvas) -> Void) -> CGImage? {
        let (width, height) = pixels(region, scale)
        let row = width * (deep ? 16 : 4)
        guard let a = calloc(height, row) else { return nil }
        var keep = false
        defer { if !keep { free(a) } }
        guard let canvas = Canvas(region: region, width: width, height: height, space: space, deep: deep, data: a, row: row) else { return nil }
        paint(canvas)
        canvas.context.flush()
        let sx = sigma * CGFloat(width) / region.width, sy = sigma * CGFloat(height) / region.height
        if max(sx, sy) > 0.2 {
            guard let b = malloc(height * row) else { return nil }
            defer { free(b) }
            var first = vImage_Buffer(data: a, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: row)
            var second = vImage_Buffer(data: b, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: row)
            let across = weights(max(sx, 0.2)), down = weights(max(sy, 0.2)), edge = vImage_Flags(kvImageEdgeExtend)
            if deep {
                vImageConvolve_ARGBFFFF(&first, &second, nil, 0, 0, across, 1, UInt32(across.count), nil, edge)
                vImageConvolve_ARGBFFFF(&second, &first, nil, 0, 0, down, UInt32(down.count), 1, nil, edge)
            } else {
                func whole(_ w: [Float]) -> ([Int16], Int32) {
                    let n = w.map { Int16(($0 * 32_768).rounded()) }
                    return (n, n.reduce(0) { $0 + Int32($1) })
                }
                let (h, hd) = whole(across), (v, vd) = whole(down)
                vImageConvolveWithBias_ARGB8888(&first, &second, nil, 0, 0, h, 1, UInt32(h.count), hd, hd / 2, nil, edge)
                vImageConvolveWithBias_ARGB8888(&second, &first, nil, 0, 0, v, UInt32(v.count), 1, vd, vd / 2, nil, edge)
            }
        }
        guard let provider = CGDataProvider(dataInfo: nil, data: a, size: height * row, releaseData: { _, p, _ in free(UnsafeMutableRawPointer(mutating: p)) }) else { return nil }
        keep = true
        return CGImage(width: width, height: height, bitsPerComponent: deep ? 32 : 8, bitsPerPixel: deep ? 128 : 32, bytesPerRow: row, space: space,
                       bitmapInfo: canvas.context.bitmapInfo, provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
