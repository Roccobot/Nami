import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Draws a vector file as pixels. `longestSide` is the longest side of the result in pixels, or nil
/// for the size the file states. Called away from the main thread, also for several files at a time.
public typealias VectorRasterizer = @Sendable (_ url: URL, _ longestSide: Int?) -> CGImage?

/// Vector originals. ImageIO does not read them: they are drawn as pixels first, and the result is
/// what the chain works on.
public enum VectorImages {
    /// Longest side, in pixels, of a vector original when it enters the chain.
    public static let inputLongestSide = 2048
    /// Longest side a vector file is ever drawn at.
    static let maxSide = 16_384

    public static let typeIdentifier = "public.svg-image"

    /// The file is a vector image the module draws, judged by its extension.
    public static func handles(_ url: URL) -> Bool { url.pathExtension.lowercased() == "svg" }

    /// The size the file states, in points. nil when AppKit cannot read it.
    public static func naturalSize(of url: URL) -> CGSize? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        let size = image.size
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return nil }
        return size
    }

    /// The pixels a drawing of `natural` has with this longest side: the proportions stay, each side is at least 1.
    public static func pixelSize(for natural: CGSize, longestSide: Int?) -> (width: Int, height: Int) {
        let longest = max(natural.width, natural.height)
        let wanted = longestSide.map { CGFloat(min(max($0, 1), maxSide)) } ?? min(longest.rounded(), CGFloat(maxSide))
        let scale = wanted / longest
        return (max(1, safeInt((natural.width * scale).rounded())), max(1, safeInt((natural.height * scale).rounded())))
    }

    /// The drawing AppKit makes of the file, in sRGB with its transparency.
    public static let appKit: VectorRasterizer = { url, longestSide in
        guard let image = NSImage(contentsOf: url) else { return nil }
        let natural = image.size
        guard natural.width.isFinite, natural.height.isFinite, natural.width > 0, natural.height > 0 else { return nil }
        let (width, height) = pixelSize(for: natural, longestSide: longestSide)
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: ColorSpaces.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        let graphics = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        image.draw(in: CGRect(x: 0, y: 0, width: width, height: height), from: .zero, operation: .copy, fraction: 1)
        graphics.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }

    /// A drawing as the PNG the chain opens: 8 bits per channel, sRGB, transparency kept.
    static func png(_ image: CGImage) -> Data? {
        var picture = image
        // A drawing in another space is brought to sRGB: the file says sRGB and holds sRGB.
        if image.colorSpace.map(ColorSpaces.isSRGB) != true || image.bitsPerComponent != 8 {
            guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: ColorSpaces.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.setBlendMode(.copy)
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let converted = ctx.makeImage() else { return nil }
            picture = converted
        }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, picture, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }
}
