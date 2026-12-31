import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Format of the output files.
///
/// Where macOS writes a format by itself there are two entries: the one of Apple, faster, and the one of
/// a library, with more options. They make the same kind of file.
public enum OutputFormat: String, Codable, CaseIterable, Sendable {
    /// Same format as the original when it can be written; otherwise JPEG.
    case sameAsSource
    case jpeg
    case jpegli
    case png
    case libpng
    case webp
    case avif
    case libavif
    case heic
    case libheif
    case tiff
    case jpegXL
    case gif

    /// The entry of Apple for a format that a library writes too; the format itself for the others.
    public var appleTwin: OutputFormat {
        switch self {
        case .jpegli: return .jpeg
        case .libpng: return .png
        case .libavif: return .avif
        case .libheif: return .heic
        default: return self
        }
    }

    /// The file is written by a library of the module, not by ImageIO.
    var isWrittenByLibrary: Bool { self == .webp || self == .jpegXL || appleTwin != self }

    /// Name of the kind of file, whoever writes it.
    var fileKind: String {
        switch appleTwin {
        case .jpeg: return "JPEG"
        case .png: return "PNG"
        case .webp: return "WebP"
        case .avif: return "AVIF"
        case .heic: return "HEIC"
        case .tiff: return "TIFF"
        case .jpegXL: return "JPEG XL"
        case .gif: return "GIF"
        default: return ""
        }
    }

    /// Name of the format as it is written everywhere, with who writes it where there is a choice.
    public var displayName: String {
        switch self {
        case .jpeg, .png, .avif, .heic: return "\(fileKind) (Apple)"
        case .jpegli, .libpng, .libavif, .libheif: return "\(fileKind) (\(rawValue))"
        default: return fileKind
        }
    }

    /// Type identifier (UTI) the files are written with.
    public var typeIdentifier: String? {
        switch self {
        case .sameAsSource: return nil
        case .jpeg, .jpegli: return "public.jpeg"
        case .png, .libpng: return "public.png"
        case .webp: return "org.webmproject.webp"
        case .avif, .libavif: return "public.avif"
        case .heic, .libheif: return "public.heic"
        case .tiff: return "public.tiff"
        case .jpegXL: return "public.jpeg-xl"
        case .gif: return "com.compuserve.gif"
        }
    }

    /// Types of an original that `sameAsSource` writes with this format.
    var sourceTypeIdentifiers: [String] {
        switch self {
        case .heic, .libheif: return ["public.heic", "public.heif"]
        default: return typeIdentifier.map { [$0] } ?? []
        }
    }

    /// Extension given to the files of this format.
    public var fileExtension: String {
        switch self {
        case .sameAsSource: return ""
        case .jpeg, .jpegli: return "jpg"
        case .png, .libpng: return "png"
        case .webp: return "webp"
        case .avif, .libavif: return "avif"
        case .heic, .libheif: return "heic"
        case .tiff: return "tif"
        case .jpegXL: return "jxl"
        case .gif: return "gif"
        }
    }

    /// Every extension in use for this format, in lower case.
    var knownExtensions: [String] {
        switch self {
        case .sameAsSource: return []
        case .jpeg, .jpegli: return ["jpg", "jpeg", "jpe", "jfif"]
        case .heic, .libheif: return ["heic", "heif"]
        case .tiff: return ["tif", "tiff"]
        default: return [fileExtension]
        }
    }

    /// Extension for a file that keeps the format of its original: the one the original already has
    /// (`photo.jpeg` stays `.jpeg`, `IMG.JPG` stays `.JPG`) when it belongs to this format, otherwise the usual one.
    public func fileExtension(keeping sourceExtension: String) -> String {
        knownExtensions.contains(sourceExtension.lowercased()) ? sourceExtension : fileExtension
    }

    /// The format keeps transparency.
    public var supportsAlpha: Bool { appleTwin != .jpeg && self != .sameAsSource }

    /// The format can hold several frames or pages.
    public var supportsMultipleFrames: Bool { self == .gif || self == .tiff || self == .webp || self == .jpegXL }

    /// The format stores the orientation of the image, so the pixels can stay as the camera wrote them.
    /// Where it does not (GIF has no such field, and ImageIO writes none in an AVIF), the pixels are
    /// straightened whatever the setting says.
    var keepsOrientation: Bool { self != .gif && self != .avif }

    /// The format is written in grayscale when the image is gray. The others are written as RGB:
    /// libwebp, libjxl, libavif and libheif are given RGB here, and ImageIO loses the picture of a gray HEIC or AVIF
    /// that has transparency.
    var writesGray: Bool { [.jpeg, .png, .tiff, .gif].contains(appleTwin) }

    /// The pixels are given to the encoder with 16 bits per channel when the original has more than 8.
    /// PNG, TIFF and JPEG XL store all of them; the others use them to round once, at the depth they write.
    var writesSixteenBits: Bool { [.png, .tiff, .jpegXL].contains(self) || appleTwin != self }

    /// Longest side the format can hold, in pixels; nil when the format sets no limit that matters here.
    public var maxPixelSide: Int? {
        switch self {
        case .webp: return 16_383
        case .jpeg: return 65_535
        case .jpegli: return 65_500
        case .gif: return 65_500
        case .libavif, .libheif: return 65_535
        default: return nil
        }
    }

    /// Most pixels the format can hold, sides rounded up to even; nil when there is no limit that matters here.
    /// x265 stops at the largest picture of the HEVC standard, which macOS gets around with tiles.
    public var maxPixelArea: Int? { self == .libheif ? 142_606_336 : nil }

    /// The format can be written on this Mac, now.
    /// ImageIO is asked every time: it depends on the macOS version.
    public var isWritable: Bool {
        guard let uti = typeIdentifier else { return true }
        switch self {
        case _ where isWrittenByLibrary:
            return true
        default:
            let ids = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
            return ids.contains(uti)
        }
    }

    /// Formats that this Mac can write, among those supported.
    public static var writableFormats: [OutputFormat] { allCases.filter { $0 != .sameAsSource && $0.isWritable } }

    /// Actual format for a source file with this UTI.
    public static func resolved(_ format: OutputFormat, sourceType: String?) -> OutputFormat {
        guard format == .sameAsSource else { return format }
        // A vector original enters the chain as a PNG.
        if sourceType == VectorImages.typeIdentifier { return .png }
        if let src = sourceType,
           // The entry of Apple comes first; the one of the library is for a macOS that cannot write the format.
           let match = allCases.first(where: { $0.sourceTypeIdentifiers.contains(src) && $0.isWritable }) {
            return match
        }
        // When the format of the original cannot be written, JPEG is used.
        return .jpeg
    }
}

/// Types that ImageIO reads but the module does not convert: Windows icons and cursors.
let unsupportedSourceTypes: Set<String> = ["com.microsoft.ico", "com.microsoft.cur"]

/// Formats that the module converts on this Mac (UTI): what ImageIO reads, minus the types left out,
/// plus the vector files it draws first.
public func readableTypeIdentifiers() -> [String] {
    ((CGImageSourceCopyTypeIdentifiers() as? [String]) ?? []).filter { !unsupportedSourceTypes.contains($0) }
        + VectorImages.types.map(\.identifier).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
}

/// Types of the files the module converts on this Mac, read once.
enum ConvertibleTypes {
    static let readable: [UTType] = readableTypeIdentifiers().compactMap { UTType($0) }
    static let excluded: [UTType] = unsupportedSourceTypes.compactMap { UTType($0) }

    static func contains(_ type: UTType) -> Bool {
        !excluded.contains { type.conforms(to: $0) } && readable.contains { type.conforms(to: $0) }
    }
}

/// Types to offer in a panel that chooses the files to convert.
public func convertibleContentTypes() -> [UTType] { ConvertibleTypes.readable }

/// The file is an image the module converts on this Mac, judged by its extension: the content is read
/// only when the file is converted.
public func isConvertibleImage(_ url: URL) -> Bool {
    if VectorImages.handles(url) { return true }
    guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
    // Of the vector files only the ones the module draws, which it knows by their extension.
    if VectorImages.types.contains(where: { type.conforms(to: $0) }) { return false }
    return ConvertibleTypes.contains(type)
}

/// Formats that ImageIO writes on this Mac (UTI).
public func writableTypeIdentifiers() -> [String] {
    (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
}

// MARK: - Settings by format

public struct JPEGSettings: Codable, Hashable, Sendable {
    /// Quality 0-100.
    public var quality = 85
    public var progressive = false
    public init() {}
    private enum K: String, CodingKey { case quality, progressive }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        quality = c.value(.quality, 85); progressive = c.value(.progressive, false)
    }
    var normalized: JPEGSettings { var s = self; s.quality = clamp(quality, 0...100); return s }
}

public struct PNGSettings: Codable, Hashable, Sendable {
    public var interlaced = false
    public init() {}
    private enum K: String, CodingKey { case interlaced }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self); interlaced = c.value(.interlaced, false)
    }
}

public struct WebPSettings: Codable, Hashable, Sendable {
    public var quality = 80
    /// Lossless by default.
    public var lossless = true
    /// Compression effort 0-6.
    public var method = 4
    /// The kind of image, for the lossy compression. Choosing one sets its filter as well: `choose`.
    public var preset: WebPPresetKind = .standard
    /// Strength of the filter that hides the edges of the blocks, 0-100 (lossy).
    public var filterStrength = 60
    /// Sharpness that the filter leaves, 0-7: 0 is the sharpest (lossy).
    public var filterSharpness = 0
    /// More precise and slower conversion of the colors (lossy).
    public var sharpYUV = false
    /// Size to aim at, in kB; 0: the quality decides (lossy).
    public var targetSize = 0
    /// Largest size to aim at, in kB.
    public static let targetSizeRange = 0...100_000
    public init() {}
    private enum K: String, CodingKey { case quality, lossless, method, preset, filterStrength, filterSharpness, sharpYUV, targetSize }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        quality = c.value(.quality, 80); lossless = c.value(.lossless, true); method = c.value(.method, 4)
        preset = c.value(.preset, .standard); filterStrength = c.value(.filterStrength, preset.filter.strength)
        filterSharpness = c.value(.filterSharpness, preset.filter.sharpness); sharpYUV = c.value(.sharpYUV, false); targetSize = c.value(.targetSize, 0)
    }
    /// Takes a kind of image together with its filter, which can then be changed.
    public mutating func choose(_ kind: WebPPresetKind) {
        preset = kind
        filterStrength = kind.filter.strength
        filterSharpness = kind.filter.sharpness
    }
    var normalized: WebPSettings {
        var s = self
        s.quality = clamp(quality, 0...100); s.method = clamp(method, 0...6)
        s.filterStrength = clamp(filterStrength, 0...100); s.filterSharpness = clamp(filterSharpness, 0...7)
        s.targetSize = clamp(targetSize, WebPSettings.targetSizeRange)
        return s
    }
}

/// The kinds of image libwebp has settings for.
public enum WebPPresetKind: String, Codable, CaseIterable, Sendable {
    case standard, picture, photo, drawing, icon, text

    /// Strength and sharpness of the filter that libwebp has for this kind of image.
    public var filter: (strength: Int, sharpness: Int) {
        switch self {
        case .standard: return (60, 0)
        case .picture: return (35, 4)
        case .photo: return (30, 3)
        case .drawing: return (10, 6)
        case .icon, .text: return (0, 0)
        }
    }
}

public struct AVIFSettings: Codable, Hashable, Sendable {
    /// Quality 0-100. ImageIO has no lossless AVIF: 100 is the highest quality it writes.
    public var quality = 95
    public init() {}
    private enum K: String, CodingKey { case quality }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        quality = c.value(.quality, 95)
    }
    var normalized: AVIFSettings { var s = self; s.quality = clamp(quality, 0...100); return s }
}

public struct HEICSettings: Codable, Hashable, Sendable {
    /// Quality 0-100.
    public var quality = 85
    public init() {}
    private enum K: String, CodingKey { case quality }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        quality = c.value(.quality, 85)
    }
    var normalized: HEICSettings { var s = self; s.quality = clamp(quality, 0...100); return s }
}

public struct JPEGXLSettings: Codable, Hashable, Sendable {
    public var quality = 80
    /// Lossless by default.
    public var lossless = true
    /// Effort 1-10.
    public var effort = 7
    public init() {}
    private enum K: String, CodingKey { case quality, lossless, effort }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        quality = c.value(.quality, 80); lossless = c.value(.lossless, true); effort = c.value(.effort, 7)
    }
    var normalized: JPEGXLSettings { var s = self; s.quality = clamp(quality, 0...100); s.effort = clamp(effort, 1...10); return s }
}

/// How much of the color detail is kept: 4:4:4 all of it, 4:2:2 half, 4:2:0 a quarter.
public enum ChromaSubsampling: String, Codable, CaseIterable, Sendable {
    case full = "444", half = "422", quarter = "420"
}

public struct JpegliSettings: Codable, Hashable, Sendable {
    /// Quality 0-100.
    public var quality = 85
    public var chroma: ChromaSubsampling = .full
    public var progressive = true
    /// Huffman tables made for the image. A progressive JPEG always has them.
    public var optimizeHuffman = true
    /// More compression where the eye does not notice it.
    public var adaptiveQuantization = true
    /// Smoothing of the pixels before the compression, 0-100.
    public var smoothing = 0
    public init() {}
    private enum K: String, CodingKey { case quality, chroma, progressive, optimizeHuffman, adaptiveQuantization, smoothing }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        quality = c.value(.quality, 85); chroma = c.value(.chroma, .full); progressive = c.value(.progressive, true)
        optimizeHuffman = c.value(.optimizeHuffman, true); adaptiveQuantization = c.value(.adaptiveQuantization, true)
        smoothing = c.value(.smoothing, 0)
    }
    var normalized: JpegliSettings {
        var s = self; s.quality = clamp(quality, 0...100); s.smoothing = clamp(smoothing, 0...100); return s
    }
}

/// What a PNG stores for each row of pixels, before compressing it.
public enum PNGFilter: String, Codable, CaseIterable, Sendable {
    /// The best one for each row.
    case adaptive
    case none, sub, up, average, paeth
}

public struct LibpngSettings: Codable, Hashable, Sendable {
    /// Compression 0-9. PNG never loses anything: a higher level only takes longer.
    public var level = 6
    public var filter: PNGFilter = .adaptive
    public var interlaced = false
    public init() {}
    private enum K: String, CodingKey { case level, filter, interlaced }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        level = c.value(.level, 6); filter = c.value(.filter, .adaptive); interlaced = c.value(.interlaced, false)
    }
    var normalized: LibpngSettings { var s = self; s.level = clamp(level, 0...9); return s }
}

/// Bits per channel of an AVIF.
public enum AVIFDepth: String, Codable, CaseIterable, Sendable {
    /// 8 for an original with 8 bits, more for the others.
    case automatic
    case eight = "8", ten = "10", twelve = "12"
}

public struct LibavifSettings: Codable, Hashable, Sendable {
    /// Quality 0-100.
    public var quality = 80
    public var lossless = false
    /// Lossless keeps all the color detail, whatever is chosen here.
    public var chroma: ChromaSubsampling = .full
    public var depth: AVIFDepth = .automatic
    /// Speed 0-10: 10 is the fastest, 0 gives the smallest files.
    public var speed = 6
    public init() {}
    private enum K: String, CodingKey { case quality, lossless, chroma, depth, speed }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        quality = c.value(.quality, 80); lossless = c.value(.lossless, false); chroma = c.value(.chroma, .full)
        depth = c.value(.depth, .automatic); speed = c.value(.speed, 6)
    }
    var normalized: LibavifSettings { var s = self; s.quality = clamp(quality, 0...100); s.speed = clamp(speed, 0...10); return s }

    /// Bits per channel for an image of 8 or 16. Lossless keeps those of the original, or the most an AVIF holds,
    /// whatever is chosen in `depth`.
    func bits(source: Int) -> Int {
        if lossless { return source <= 8 ? 8 : 12 }
        switch depth {
        case .automatic: return source <= 8 ? 8 : 10
        case .eight: return 8
        case .ten: return 10
        case .twelve: return 12
        }
    }
}

/// Bits per channel of a HEIC.
public enum HEICDepth: String, Codable, CaseIterable, Sendable {
    /// 8 for an original with 8 bits, 10 for the others.
    case automatic
    case eight = "8", ten = "10"
}

/// How long x265 looks for the best way to compress: from the fastest to the smallest files.
public enum X265Preset: String, Codable, CaseIterable, Sendable {
    case ultrafast, superfast, veryfast, faster, fast, medium, slow, slower, veryslow, placebo
}

/// What x265 takes care of.
public enum X265Tune: String, Codable, CaseIterable, Sendable {
    /// The look of the image.
    case ssim
    /// The difference between the pixels.
    case psnr
    /// The grain of film.
    case grain
}

public struct LibheifSettings: Codable, Hashable, Sendable {
    /// Quality 0-100. The scale is not the one of Apple: 55 weighs about as much as 80 there.
    public var quality = 55
    public var lossless = false
    /// Lossless keeps all the color detail, whatever is chosen here.
    public var chroma: ChromaSubsampling = .quarter
    public var depth: HEICDepth = .automatic
    public var preset: X265Preset = .slow
    public var tune: X265Tune = .ssim
    public init() {}
    private enum K: String, CodingKey { case quality, lossless, chroma, depth, preset, tune }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        quality = c.value(.quality, 55); lossless = c.value(.lossless, false); chroma = c.value(.chroma, .quarter)
        depth = c.value(.depth, .automatic); preset = c.value(.preset, .slow); tune = c.value(.tune, .ssim)
    }
    var normalized: LibheifSettings { var s = self; s.quality = clamp(quality, 0...100); return s }

    /// Bits per channel for an image of 8 or 16. Lossless keeps those of the original, or the most x265 writes,
    /// whatever is chosen in `depth`.
    func bits(source: Int) -> Int {
        if lossless { return source <= 8 ? 8 : 10 }
        switch depth {
        case .automatic: return source <= 8 ? 8 : 10
        case .eight: return 8
        case .ten: return 10
        }
    }
}

public enum TIFFCompression: String, Codable, CaseIterable, Sendable {
    case none, lzw, zip, packBits

    var tagValue: Int {
        switch self { case .none: return 1; case .lzw: return 5; case .zip: return 8; case .packBits: return 32773 }
    }
}

public struct TIFFSettings: Codable, Hashable, Sendable {
    public var compression: TIFFCompression = .lzw
    public init() {}
    private enum K: String, CodingKey { case compression }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self); compression = c.value(.compression, .lzw)
    }
}

/// Timing of the animations, used by GIF, WebP and JPEG XL.
public struct GIFSettings: Codable, Hashable, Sendable {
    /// Longest and shortest duration of a frame that every animated format can hold (seconds).
    static let delayRange = 0.01...655.35
    /// Most repetitions that every animated format can hold.
    public static let loopRange = 0...65_535

    /// Delay between the frames when the original does not state it (seconds).
    public var defaultFrameDelay = 0.1
    /// Repetitions: 0 = forever.
    public var loopCount = 0
    public init() {}
    private enum K: String, CodingKey { case defaultFrameDelay, loopCount }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        defaultFrameDelay = c.value(.defaultFrameDelay, 0.1); loopCount = c.value(.loopCount, 0)
    }

    /// A duration read from a file or from a preset, brought inside what the formats can hold.
    static func delay(_ seconds: Double, fallback: Double = 0.1) -> Double {
        seconds.isFinite && seconds > 0 ? clamp(seconds, delayRange) : fallback
    }

    static func loops(_ count: Int) -> Int { clamp(count, loopRange) }

    var normalized: GIFSettings {
        var s = self
        s.defaultFrameDelay = GIFSettings.delay(defaultFrameDelay)
        s.loopCount = GIFSettings.loops(loopCount)
        return s
    }
}

/// Settings of every format, saved in the recipe.
public struct FormatSettings: Codable, Hashable, Sendable {
    public var jpeg = JPEGSettings()
    public var png = PNGSettings()
    public var webp = WebPSettings()
    public var avif = AVIFSettings()
    public var heic = HEICSettings()
    public var tiff = TIFFSettings()
    public var jpegXL = JPEGXLSettings()
    public var gif = GIFSettings()
    public var jpegli = JpegliSettings()
    public var libpng = LibpngSettings()
    public var libavif = LibavifSettings()
    public var libheif = LibheifSettings()
    public init() {}

    private enum K: String, CodingKey { case jpeg, png, webp, avif, heic, tiff, jpegXL, gif, jpegli, libpng, libavif, libheif }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        jpeg = c.value(.jpeg, JPEGSettings()); png = c.value(.png, PNGSettings())
        webp = c.value(.webp, WebPSettings()); avif = c.value(.avif, AVIFSettings())
        heic = c.value(.heic, HEICSettings())
        tiff = c.value(.tiff, TIFFSettings()); jpegXL = c.value(.jpegXL, JPEGXLSettings())
        gif = c.value(.gif, GIFSettings())
        jpegli = c.value(.jpegli, JpegliSettings()); libpng = c.value(.libpng, LibpngSettings())
        libavif = c.value(.libavif, LibavifSettings()); libheif = c.value(.libheif, LibheifSettings())
    }

    /// The same settings with every value inside its range.
    var normalized: FormatSettings {
        var s = self
        s.jpeg = jpeg.normalized; s.webp = webp.normalized; s.avif = avif.normalized; s.heic = heic.normalized
        s.jpegXL = jpegXL.normalized; s.gif = gif.normalized
        s.jpegli = jpegli.normalized; s.libpng = libpng.normalized
        s.libavif = libavif.normalized; s.libheif = libheif.normalized
        return s
    }

    /// ImageIO options for an image (not for the file).
    func imageProperties(for format: OutputFormat) -> [CFString: Any] {
        switch format {
        case .jpeg:
            var p: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: Double(jpeg.normalized.quality) / 100]
            if jpeg.progressive { p[kCGImagePropertyJFIFDictionary] = [kCGImagePropertyJFIFIsProgressive: true] }
            return p
        case .png:
            return [kCGImagePropertyPNGDictionary: [kCGImagePropertyPNGInterlaceType: png.interlaced ? 1 : 0]]
        case .avif:
            // ImageIO refuses an AVIF at quality 1.0: the top of the scale is just below it.
            return [kCGImageDestinationLossyCompressionQuality: min(Double(avif.normalized.quality) / 100, 0.99)]
        case .heic:
            return [kCGImageDestinationLossyCompressionQuality: Double(heic.normalized.quality) / 100]
        case .tiff:
            return [kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFCompression: tiff.compression.tagValue]]
        case .webp, .jpegXL, .gif, .sameAsSource, .jpegli, .libpng, .libavif, .libheif:
            return [:]
        }
    }
}
