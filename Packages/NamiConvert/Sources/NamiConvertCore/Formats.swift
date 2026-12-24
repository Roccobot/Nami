import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Format of the output files.
public enum OutputFormat: String, Codable, CaseIterable, Sendable {
    /// Same format as the original when it can be written; otherwise JPEG.
    case sameAsSource
    case jpeg
    case png
    case webp
    case avif
    case heic
    case tiff
    case jpegXL
    case gif

    /// Name of the format as it is written everywhere. Empty for `sameAsSource`.
    public var displayName: String {
        switch self {
        case .sameAsSource: return ""
        case .jpeg: return "JPEG"
        case .png: return "PNG"
        case .webp: return "WebP"
        case .avif: return "AVIF"
        case .heic: return "HEIC"
        case .tiff: return "TIFF"
        case .jpegXL: return "JPEG XL"
        case .gif: return "GIF"
        }
    }

    /// Type identifier (UTI) the files are written with.
    public var typeIdentifier: String? {
        switch self {
        case .sameAsSource: return nil
        case .jpeg: return "public.jpeg"
        case .png: return "public.png"
        case .webp: return "org.webmproject.webp"
        case .avif: return "public.avif"
        case .heic: return "public.heic"
        case .tiff: return "public.tiff"
        case .jpegXL: return "public.jpeg-xl"
        case .gif: return "com.compuserve.gif"
        }
    }

    /// Types of an original that `sameAsSource` writes with this format.
    var sourceTypeIdentifiers: [String] {
        switch self {
        case .heic: return ["public.heic", "public.heif"]
        default: return typeIdentifier.map { [$0] } ?? []
        }
    }

    /// Extension given to the files of this format.
    public var fileExtension: String {
        switch self {
        case .sameAsSource: return ""
        case .jpeg: return "jpg"
        case .png: return "png"
        case .webp: return "webp"
        case .avif: return "avif"
        case .heic: return "heic"
        case .tiff: return "tif"
        case .jpegXL: return "jxl"
        case .gif: return "gif"
        }
    }

    /// Every extension in use for this format, in lower case.
    var knownExtensions: [String] {
        switch self {
        case .sameAsSource: return []
        case .jpeg: return ["jpg", "jpeg", "jpe", "jfif"]
        case .heic: return ["heic", "heif"]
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
    public var supportsAlpha: Bool { self != .jpeg && self != .sameAsSource }

    /// The format can hold several frames or pages.
    public var supportsMultipleFrames: Bool { self == .gif || self == .tiff || self == .webp || self == .jpegXL }

    /// The format stores the orientation of the image, so the pixels can stay as the camera wrote them.
    /// Where it does not (GIF has no such field, and ImageIO writes none in an AVIF), the pixels are
    /// straightened whatever the setting says.
    var keepsOrientation: Bool { self != .gif && self != .avif }

    /// The format is written in grayscale when the image is gray. The others are written as RGB:
    /// libwebp and libjxl are given RGB here, and ImageIO loses the picture of a gray HEIC or AVIF
    /// that has transparency.
    var writesGray: Bool { self == .jpeg || self == .png || self == .tiff || self == .gif }

    /// The format is written with 16 bits per channel when the original has more than 8.
    var writesSixteenBits: Bool { self == .png || self == .tiff || self == .jpegXL }

    /// Longest side the format can hold, in pixels; nil when the format sets no limit that matters here.
    public var maxPixelSide: Int? {
        switch self {
        case .webp: return 16_383
        case .jpeg: return 65_535
        case .gif: return 65_500
        default: return nil
        }
    }

    /// The format can be written on this Mac, now.
    /// ImageIO is asked every time: it depends on the macOS version.
    public var isWritable: Bool {
        guard let uti = typeIdentifier else { return true }
        switch self {
        case .webp, .jpegXL:
            // Apple does not write them: libwebp and libjxl, included in the package, do.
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
        if let src = sourceType,
           let match = allCases.first(where: { $0.sourceTypeIdentifiers.contains(src) }), match.isWritable {
            return match
        }
        // When the format of the original cannot be written, JPEG is used.
        return .jpeg
    }
}

/// Types that ImageIO reads but the module does not convert: Windows icons and cursors.
let unsupportedSourceTypes: Set<String> = ["com.microsoft.ico", "com.microsoft.cur"]

/// Formats that the module converts on this Mac (UTI): what ImageIO reads, minus the types left out.
public func readableTypeIdentifiers() -> [String] {
    ((CGImageSourceCopyTypeIdentifiers() as? [String]) ?? []).filter { !unsupportedSourceTypes.contains($0) }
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
    guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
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
    public init() {}
    private enum K: String, CodingKey { case quality, lossless, method }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        quality = c.value(.quality, 80); lossless = c.value(.lossless, true); method = c.value(.method, 4)
    }
    var normalized: WebPSettings { var s = self; s.quality = clamp(quality, 0...100); s.method = clamp(method, 0...6); return s }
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

public enum TIFFCompression: String, Codable, CaseIterable, Sendable {
    case none, lzw, packBits

    var tagValue: Int {
        switch self { case .none: return 1; case .lzw: return 5; case .packBits: return 32773 }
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
    public init() {}

    private enum K: String, CodingKey { case jpeg, png, webp, avif, heic, tiff, jpegXL, gif }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        jpeg = c.value(.jpeg, JPEGSettings()); png = c.value(.png, PNGSettings())
        webp = c.value(.webp, WebPSettings()); avif = c.value(.avif, AVIFSettings())
        heic = c.value(.heic, HEICSettings())
        tiff = c.value(.tiff, TIFFSettings()); jpegXL = c.value(.jpegXL, JPEGXLSettings())
        gif = c.value(.gif, GIFSettings())
    }

    /// The same settings with every value inside its range.
    var normalized: FormatSettings {
        var s = self
        s.jpeg = jpeg.normalized; s.webp = webp.normalized; s.avif = avif.normalized; s.heic = heic.normalized
        s.jpegXL = jpegXL.normalized; s.gif = gif.normalized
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
        case .webp, .jpegXL, .gif, .sameAsSource:
            return [:]
        }
    }
}
