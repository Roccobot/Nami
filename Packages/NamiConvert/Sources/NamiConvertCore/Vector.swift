import AppKit
import CoreGraphics
import ImageIO
import PDFKit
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

    /// The type every vector original has in the chain, whatever its extension.
    public static let typeIdentifier = "public.svg-image"

    /// Extensions of the vector files: an SVG, a compressed SVG and an Illustrator document.
    public static let extensions = ["svg", "svgz", "ai"]

    /// The types of those files, for a panel.
    static let types: [UTType] = extensions.compactMap { UTType(filenameExtension: $0) }

    /// The file is a vector image the module draws, judged by its extension.
    public static func handles(_ url: URL) -> Bool { extensions.contains(url.pathExtension.lowercased()) }

    /// What AppKit draws of a file.
    private enum Drawing {
        case image(NSImage)
        /// The first artboard of an Illustrator document.
        case page(CGPDFPage, of: PDFDocument)

        init?(_ url: URL) {
            if VectorImages.isIllustrator(url) {
                guard let document = VectorImages.illustratorDocument(at: url), let page = document.page(at: 0)?.pageRef else { return nil }
                self = .page(page, of: document)
            } else {
                guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
                      let image = NSImage(data: Gzip.isGzip(data) ? Gzip.inflate(data) ?? Data() : data) else { return nil }
                self = .image(image)
            }
        }

        /// The size it states, in points. nil when there is nothing to draw.
        var size: CGSize? {
            var size: CGSize
            switch self {
            case .image(let image): size = image.size
            case .page(let page, _):
                size = page.getBoxRect(.cropBox).size
                if page.rotationAngle % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
            }
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return nil }
            return size
        }

        /// Draws it over the whole context.
        func draw(in ctx: CGContext) {
            let area = CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height)
            switch self {
            case .image(let image):
                let graphics = NSGraphicsContext(cgContext: ctx, flipped: false)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = graphics
                image.draw(in: area, from: .zero, operation: .copy, fraction: 1)
                graphics.flushGraphics()
                NSGraphicsContext.restoreGraphicsState()
            case .page(let page, _):
                // The transform of the page never enlarges it: the context does.
                guard let size = size else { return }
                ctx.scaleBy(x: area.width / size.width, y: area.height / size.height)
                ctx.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true))
                ctx.clip(to: page.getBoxRect(.cropBox))
                ctx.drawPDFPage(page)
            }
        }
    }

    private static func isIllustrator(_ url: URL) -> Bool { url.pathExtension.lowercased() == "ai" }

    /// The PDF an Illustrator document has inside. nil for a document saved without it: an old one is
    /// PostScript, a new one has a page that only says so in words.
    private static func illustratorDocument(at url: URL) -> PDFDocument? {
        guard let document = PDFDocument(url: url), !document.isLocked, let page = document.page(at: 0),
              page.string?.contains("saved without PDF Content") != true else { return nil }
        return document
    }

    /// The drawing of a file with a rasterizer. An Illustrator document without a PDF inside is refused
    /// first: a rasterizer could take the page that says so for the drawing.
    static func draw(_ url: URL, longestSide: Int?, with rasterizer: VectorRasterizer) -> CGImage? {
        isIllustrator(url) && illustratorDocument(at: url) == nil ? nil : rasterizer(url, longestSide)
    }

    /// The size the file states, in points. nil when AppKit cannot read it.
    public static func naturalSize(of url: URL) -> CGSize? { Drawing(url)?.size }

    /// The pixels a drawing of `natural` has with this longest side: the proportions stay, each side is at least 1.
    public static func pixelSize(for natural: CGSize, longestSide: Int?) -> (width: Int, height: Int) {
        let longest = max(natural.width, natural.height)
        let wanted = longestSide.map { CGFloat(min(max($0, 1), maxSide)) } ?? min(longest.rounded(), CGFloat(maxSide))
        let scale = wanted / longest
        return (max(1, safeInt((natural.width * scale).rounded())), max(1, safeInt((natural.height * scale).rounded())))
    }

    /// The drawing AppKit makes of the file, in sRGB with its transparency.
    public static let appKit: VectorRasterizer = { url, longestSide in
        guard let drawing = Drawing(url), let natural = drawing.size else { return nil }
        let (width, height) = pixelSize(for: natural, longestSide: longestSide)
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: ColorSpaces.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        drawing.draw(in: ctx)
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
