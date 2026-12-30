import Foundation
import CoreGraphics

// Small helper to decode with default values.
extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

/// Brings a value inside a range.
func clamp<T: Comparable>(_ v: T, _ range: ClosedRange<T>) -> T { min(max(v, range.lowerBound), range.upperBound) }

/// Where the converted files go.
public enum Destination: String, Codable, CaseIterable, Sendable {
    /// Subfolder next to each original.
    case subfolder
    /// Same folder as the original.
    case sourceFolder
    /// A chosen folder (default).
    case folder
}

/// What to do when the output file already exists.
public enum ConflictPolicy: String, Codable, CaseIterable, Sendable {
    /// Adds _1, _2... to the name (default).
    case rename
    /// Asks, through the handler passed to `convert`.
    case ask
    case skip
    case replace
}

/// Letter case of the file name.
public enum LetterCase: String, Codable, CaseIterable, Sendable {
    case unchanged
    case allLowercase
    case allUppercase
    case nameLowercase
    case nameUppercase
    case extensionLowercase
    case extensionUppercase
    case capitalizeWords
}

/// Color profile of the output files.
public enum ColorProfilePolicy: String, Codable, CaseIterable, Sendable {
    /// Keeps the color space of the original (default).
    case keep
    /// Converts the colors to sRGB and embeds the sRGB profile.
    case convertToSRGB
    /// Converts the colors to Display P3 and embeds its profile.
    case displayP3
    /// Converts the colors to Adobe RGB (1998) and embeds its profile.
    case adobeRGB
    /// Converts the picture to gray, with a gamma of 2.2.
    case gray
    /// Converts the colors to the profile of a file, `OutputSettings.colorProfilePath`.
    case file
    /// Pixels in sRGB, no embedded profile.
    case remove
}

/// How the colors outside a profile are brought into it. It matters for the profiles read from a file
/// that hold tables, as those of printers and papers do.
public enum RenderingIntent: String, Codable, CaseIterable, Sendable {
    case perceptual
    case relativeColorimetric
    case saturation
    case absoluteColorimetric

    var coreGraphics: CGColorRenderingIntent {
        switch self {
        case .perceptual: return .perceptual
        case .relativeColorimetric: return .relativeColorimetric
        case .saturation: return .saturation
        case .absoluteColorimetric: return .absoluteColorimetric
        }
    }
}

/// Which metadata the output files keep.
public struct MetadataPolicy: Codable, Hashable, Sendable {
    public var keepEXIF = true
    public var keepIPTC = true
    public var keepXMP = true
    /// Where the picture was taken. A file of settings has the opposite, `removeGPS`, as it always had.
    public var keepGPS = true

    public init(keepEXIF: Bool = true, keepIPTC: Bool = true, keepXMP: Bool = true, keepGPS: Bool = true) {
        self.keepEXIF = keepEXIF; self.keepIPTC = keepIPTC; self.keepXMP = keepXMP; self.keepGPS = keepGPS
    }

    private enum Keys: String, CodingKey { case keepEXIF, keepIPTC, keepXMP, removeGPS }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        keepEXIF = c.value(.keepEXIF, true); keepIPTC = c.value(.keepIPTC, true)
        keepXMP = c.value(.keepXMP, true); keepGPS = !c.value(.removeGPS, false)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(keepEXIF, forKey: .keepEXIF); try c.encode(keepIPTC, forKey: .keepIPTC)
        try c.encode(keepXMP, forKey: .keepXMP); try c.encode(!keepGPS, forKey: .removeGPS)
    }
}

/// Output settings.
public struct OutputSettings: Codable, Hashable, Sendable {
    public var format: OutputFormat = .jpeg
    public var formats = FormatSettings()

    public var destination: Destination = .folder
    /// Name of the subfolder, for `.subfolder`.
    public var subfolderName = "NamiConvert"
    /// Path of the folder, for `.folder`.
    public var folderPath = "~/Desktop/NamiConvert"
    /// With `.folder`: recreates the subfolders, starting from the folder shared by the originals.
    public var keepFolderStructure = false

    /// Pattern of the name, without the extension. See `FileNamer` for the placeholders.
    public var filenamePattern = "{name}"
    public var letterCase: LetterCase = .unchanged
    /// First value of the `#` counter.
    public var counterStart = 1

    public var conflictPolicy: ConflictPolicy = .rename
    /// Allows the originals to be replaced. Without this explicit choice it never happens.
    public var allowOverwritingOriginals = false

    public var metadata = MetadataPolicy()
    public var colorProfile: ColorProfilePolicy = .keep
    /// The ICC file of the profile, for `.file`.
    public var colorProfilePath = ""
    /// For `.file`.
    public var renderingIntent: RenderingIntent = .perceptual
    /// Straightens the images by their EXIF orientation when they are opened.
    public var autoOrient = true
    /// Copies the creation and modification dates of the original.
    public var keepFileDates = false
    /// Keeps animations and multiple pages when the output format supports them.
    public var keepAnimation = true
    /// Background color for the formats without transparency.
    public var flattenColor = RGBAColor.white

    public init() {}

    private enum Keys: String, CodingKey {
        case format, formats, destination, subfolderName, folderPath, keepFolderStructure
        case filenamePattern, letterCase, counterStart, conflictPolicy, allowOverwritingOriginals
        case metadata, colorProfile, colorProfilePath, renderingIntent, autoOrient, keepFileDates, keepAnimation, flattenColor
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let d = OutputSettings.defaults
        format = c.value(.format, d.format)
        formats = c.value(.formats, d.formats)
        destination = c.value(.destination, d.destination)
        subfolderName = c.value(.subfolderName, d.subfolderName)
        folderPath = c.value(.folderPath, d.folderPath)
        keepFolderStructure = c.value(.keepFolderStructure, d.keepFolderStructure)
        filenamePattern = c.value(.filenamePattern, d.filenamePattern)
        letterCase = c.value(.letterCase, d.letterCase)
        counterStart = c.value(.counterStart, d.counterStart)
        conflictPolicy = c.value(.conflictPolicy, d.conflictPolicy)
        allowOverwritingOriginals = c.value(.allowOverwritingOriginals, d.allowOverwritingOriginals)
        metadata = c.value(.metadata, d.metadata)
        colorProfile = c.value(.colorProfile, d.colorProfile)
        colorProfilePath = c.value(.colorProfilePath, d.colorProfilePath)
        renderingIntent = c.value(.renderingIntent, d.renderingIntent)
        autoOrient = c.value(.autoOrient, d.autoOrient)
        keepFileDates = c.value(.keepFileDates, d.keepFileDates)
        keepAnimation = c.value(.keepAnimation, d.keepAnimation)
        flattenColor = c.value(.flattenColor, d.flattenColor)
    }

    private static let defaults = OutputSettings()

    /// The color space every file is converted to, or nil when each keeps its own.
    func chosenColorSpace() throws -> CGColorSpace? {
        switch colorProfile {
        case .keep, .remove: return nil
        case .convertToSRGB: return ColorSpaces.sRGB
        case .displayP3: return ColorSpaces.displayP3
        case .adobeRGB: return ColorSpaces.adobeRGB
        case .gray: return ColorSpaces.gray
        case .file: return try ColorSpaces.named("file", path: colorProfilePath)
        }
    }

    /// Highest first value of the counter: the names stay short and the sums never overflow.
    public static let counterRange = 0...999_999_999

    /// The same settings with every value inside its range: a preset written by hand or by another
    /// version can hold anything, and the converter works on this copy.
    func sanitized() -> OutputSettings {
        var s = self
        s.formats = formats.normalized
        s.counterStart = clamp(counterStart, OutputSettings.counterRange)
        s.flattenColor = flattenColor.clamped
        s.subfolderName = OutputSettings.folderName(subfolderName)
        return s
    }

    /// A subfolder name is one path component, cleaned like a file name: separators become a hyphen
    /// and control characters are dropped (the system calls would read a path up to the first of
    /// them). A name that would point to the folder itself or to its parent is dropped.
    static func folderName(_ raw: String) -> String {
        let name = FileNamer.cleaned(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        return name == "." || name == ".." ? "" : name
    }
}
