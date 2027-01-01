//
//  ScandaglioReader.swift
//  Nami
//
//  Scandaglio: the information of a single image or video, with the same fields and in the same
//  order as AIV (Roccobot's image viewer for Android). One flat list without sections; a field
//  without data writes no row, and neither does one that says nothing (ImageFacts.saying). The file
//  name is not a row: the panel shows it in a pill.
//

import Cocoa
import ImageIO
import UniformTypeIdentifiers

struct ScandaglioRow {
    let label: String
    /// The value as shown and as copied.
    let value: String
    /// A folder path: on screen it may wrap only between one folder and the next.
    var isPath: Bool = false
    /// More of the same value, shown in parentheses when it fits the line.
    var detail: String? = nil
    /// The place that the value tells: the maps that show it are under it.
    var place: ScandaglioPlace? = nil
}

/// Where a photo or a video was taken.
struct ScandaglioPlace: Equatable {
    let latitude: Double
    let longitude: Double

    init?(latitude: Double, longitude: Double) {
        guard let place = ImageFacts.place(latitude: latitude, longitude: longitude) else { return nil }
        self.latitude = place.latitude
        self.longitude = place.longitude
    }

    /// With the decimal point in every language, as the maps want it.
    var text: String { String(format: "%.6f, %.6f", latitude, longitude) }

    enum Map: Int, CaseIterable {
        case apple, google
        /// The names of the two services, the same in every language.
        var name: String { self == .apple ? "Apple Maps" : "Google Maps" }
    }

    /// Apple's opens in the Maps app, Google's is a page of the web and opens in the default browser.
    func url(in map: Map) -> URL? {
        switch map {
        case .apple: return URL(string: String(format: "maps://?q=%.6f,%.6f", latitude, longitude))
        case .google: return URL(string: String(format: "https://www.google.com/maps/search/?api=1&query=%.6f%%2C%.6f", latitude, longitude))
        }
    }
}

struct ScandaglioInfo {
    let url: URL
    let name: String
    let rows: [ScandaglioRow]
    /// The extended information, read only when 'Show more fields' is on.
    var extras: [ScandaglioExtra]?
}

enum ScandaglioText {
    static var information: String { NSLocalizedString("Information", comment: "Title of the panel with the information of an image or video") }
    static var valueCopied: String { NSLocalizedString("Value copied", comment: "Notice after clicking a value in the information panel") }
    static var nameCopied: String { NSLocalizedString("File name copied", comment: "Notice after clicking the file name in the information panel") }
    static var format: String { NSLocalizedString("Format", comment: "Information panel row: file format, such as JPEG or MP4") }
    static var pixels: String { NSLocalizedString("Pixels", comment: "Information panel row: width x height of an image, and megapixels") }
    static var ratio: String { NSLocalizedString("Aspect ratio", comment: "Information panel row, under the size in pixels: width to height of an image or a video, such as 16:9, when it is a well-known one") }
    static var size: String { NSLocalizedString("file-size", comment: "文件大小") }
    static var duration: String { NSLocalizedString("VideoMetadata-Duration", comment: "时长") }
    static var frames: String { NSLocalizedString("Frames", comment: "Information panel row: number of frames of an animated image") }
    static var shot: String { NSLocalizedString("Shot", comment: "Information panel row: focal length, exposure time and ISO of a photo") }
    static var coordinates: String { NSLocalizedString("Coordinates", comment: "Information panel row: GPS latitude and longitude") }
    static var altitude: String { NSLocalizedString("Altitude", comment: "Information panel row: GPS altitude") }
    static var altitudeValue: String { NSLocalizedString("%d m a.s.l.", comment: "Information panel: altitude in meters above sea level") }
    static var dateTaken: String { NSLocalizedString("Date taken", comment: "Information panel row: when the photo was taken") }
    static var lastModified: String { NSLocalizedString("Last modified", comment: "Information panel row: when the file was last modified") }
    static var colorMode: String { NSLocalizedString("Color mode", comment: "Information panel row: how the image stores its colors (RGB, CMYK...)") }
    static var grayscale: String { NSLocalizedString("Grayscale", comment: "Color mode name") }
    static var indexedColor: String { NSLocalizedString("Indexed color", comment: "Color mode name: an image with a palette") }
    static var bitsPerChannel: String { NSLocalizedString("%d bit/channel", comment: "Color mode: bits per channel, such as 8 bit/channel") }
    static var withTransparency: String { NSLocalizedString("with transparency", comment: "Color mode: the image has transparent pixels") }
    static var colors: String { NSLocalizedString("%d colors", comment: "Indexed color mode: colors in the palette, more than one") }
    static var oneColor: String { NSLocalizedString("1 color", comment: "Indexed color mode: a palette with a single color") }
    static var encoding: String { NSLocalizedString("Encoding", comment: "Information panel row: how a JPEG or PNG is encoded") }
    static var bits: String { NSLocalizedString("%d bits", comment: "Encoding: bits per sample, more than one") }
    static var progressive: String { NSLocalizedString("progressive", comment: "Encoding of a progressive JPEG") }
    static var interlaced: String { NSLocalizedString("interlaced", comment: "Encoding of an interlaced PNG") }
    static var folder: String { NSLocalizedString("Folder", comment: "文件夹") }
    static var videoCodec: String { NSLocalizedString("Video codec", comment: "Information panel row: codec of the video track (H.264, H.265...)") }
    static var audioCodec: String { NSLocalizedString("Audio codec", comment: "Information panel row: codec of the audio track (AAC, Opus...)") }
    static var frame: String { NSLocalizedString("Frame", comment: "Information panel row: width x height of a video frame") }
    static var showMoreFields: String { NSLocalizedString("Show more fields", comment: "Button under the rows of the information panel: shows the extended information") }
    static var showFewerFields: String { NSLocalizedString("Show fewer fields", comment: "Button under the rows of the information panel: hides the extended information") }
}

enum ScandaglioReader {

    /// Reads `url`, with the extended information when `extended`. Synchronous, and slow on a big
    /// video or a network volume: call it off the main thread.
    static func read(url: URL, extended: Bool = false) -> ScandaglioInfo {
        let ext = url.pathExtension.lowercased()
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let common = Common(
            bytes: values?.fileSize,
            modified: values?.contentModificationDate,
            folder: url.deletingLastPathComponent().path
        )
        let rows = globalVar.HandledVideoExtensions.contains(ext)
            ? videoRows(url: url, ext: ext, common: common)
            : imageRows(url: url, ext: ext, common: common)
        return ScandaglioInfo(url: url, name: FileNameRules.onScreen(url.lastPathComponent), rows: rows, extras: extended ? extras(url: url) : nil)
    }

    struct Common {
        let bytes: Int?
        let modified: Date?
        let folder: String
    }

    // MARK: Image

    private static func imageRows(url: URL, ext: String, common: Common) -> [ScandaglioRow] {
        let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        let props = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [String: Any] } ?? [:]
        let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
        let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any] ?? [:]
        let gps = props[kCGImagePropertyGPSDictionary as String] as? [String: Any] ?? [:]
        let header = ScandaglioBytes.header(of: url)
        var rows: [ScandaglioRow] = []
        func add(_ label: String, _ value: String?) {
            if let value = value.flatMap(ImageFacts.saying) { rows.append(ScandaglioRow(label: label, value: value)) }
        }

        add(ScandaglioText.format, imageFormat(source: source, ext: ext))
        let size = imagePixels(url: url, ext: ext, props: props)
        add(ScandaglioText.pixels, pixelsText(size))
        add(ScandaglioText.ratio, size.flatMap { ImageFacts.familiarRatioText(width: Double($0.0), height: Double($0.1)) })
        rows += sizeRow(common.bytes)
        if let motion = header.motion {
            add("FPS", motion.fps.map(fpsText))
            add(ScandaglioText.duration, animationDuration(motion.durationMs))
            add(ScandaglioText.frames, String(motion.frames))
        }
        add(ScandaglioText.shot, shotText(exif: exif))
        rows += placeRows(coordinates(gps), altitude: altitude(gps))
        let taken = (exif[kCGImagePropertyExifDateTimeOriginal as String] as? String).flatMap(exifDate)
            ?? (tiff[kCGImagePropertyTIFFDateTime as String] as? String).flatMap(exifDate)
        add(ScandaglioText.dateTaken, taken.map(moment))
        add(ScandaglioText.lastModified, common.modified.map(moment))
        let colours = header.colours ?? imageIOColours(props)
        add(ScandaglioText.colorMode, coloursText(colours, hdr: imageIsHDR(source: source, props: props, ext: ext)))
        add(ScandaglioText.encoding, header.encoding.map(encodingText))
        rows.append(ScandaglioRow(label: ScandaglioText.folder, value: common.folder, isPath: true))
        return rows
    }

    /// The format from the type ImageIO recognizes in the bytes, else from the extension.
    private static func imageFormat(source: CGImageSource?, ext: String) -> String? {
        var type: UTType?
        if let source, let id = CGImageSourceGetType(source) { type = UTType(id as String) }
        if type == nil { type = UTType(filenameExtension: ext) }
        if let mime = type?.preferredMIMEType, let kind = mimeKind(mime) { return kind }
        return ext.isEmpty ? nil : ext.uppercased()
    }

    /// AIV's rule: the MIME subtype before any '+', in capitals (image/svg+xml gives SVG).
    /// macOS gives `x-` and `vnd.` subtypes to RAW, PSD and ICO: those fall back to the extension.
    static func mimeKind(_ mime: String) -> String? {
        guard let slash = mime.lastIndex(of: "/") else { return nil }
        var sub = String(mime[mime.index(after: slash)...])
        if let plus = sub.firstIndex(of: "+") { sub = String(sub[..<plus]) }
        if sub.isEmpty || sub.hasPrefix("x-") || sub.hasPrefix("vnd.") { return nil }
        return sub.uppercased()
    }

    /// Pixel size, sides swapped for the EXIF orientations that turn the image by 90 degrees.
    private static func imagePixels(url: URL, ext: String, props: [String: Any]) -> (Int, Int)? {
        if let w = props[kCGImagePropertyPixelWidth as String] as? Int,
           let h = props[kCGImagePropertyPixelHeight as String] as? Int, w > 0, h > 0 {
            let orientation = props[kCGImagePropertyOrientation as String] as? Int ?? 1
            return (5...8).contains(orientation) ? (h, w) : (w, h)
        }
        // Vector files: ImageIO does not read them.
        guard SVGDocument.handles(url), let size = SVGDocument.size(of: url) else { return nil }
        return ImageFacts.pixels(width: size.width, height: size.height)
    }

    private static func shotText(exif: [String: Any]) -> String? {
        var lens: [String] = []
        if let focal = exif[kCGImagePropertyExifFocalLength as String] as? Double, focal > 0, focal.isFinite {
            lens.append("\(neat(focal)) mm")
        }
        if let time = exif[kCGImagePropertyExifExposureTime as String] as? Double, time > 0, time.isFinite {
            if time >= 1 {
                lens.append("\(neat(time)) s")
            } else if let fraction = ImageFacts.whole(1 / time) {
                lens.append("1/\(fraction) s")
            }
        }
        var iso: String?
        if let value = (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [Int])?.first, value > 0 {
            iso = "ISO \(value)"
        }
        let head = lens.joined(separator: ", ")
        if head.isEmpty { return iso }
        return iso.map { "\(head)\n\($0)" } ?? head
    }

    /// The coordinates, which have the buttons of the maps, and the altitude of the same place.
    static func placeRows(_ place: ScandaglioPlace?, altitude: Int?) -> [ScandaglioRow] {
        guard let place else { return [] }
        var rows = [ScandaglioRow(label: ScandaglioText.coordinates, value: place.text, place: place)]
        if let altitude { rows.append(ScandaglioRow(label: ScandaglioText.altitude, value: String(format: ScandaglioText.altitudeValue, altitude))) }
        return rows
    }

    static func coordinates(_ gps: [String: Any]) -> ScandaglioPlace? {
        guard let lat = gps[kCGImagePropertyGPSLatitude as String] as? Double,
              let lon = gps[kCGImagePropertyGPSLongitude as String] as? Double else { return nil }
        let south = (gps[kCGImagePropertyGPSLatitudeRef as String] as? String) == "S"
        let west = (gps[kCGImagePropertyGPSLongitudeRef as String] as? String) == "W"
        return ScandaglioPlace(latitude: south ? -lat : lat, longitude: west ? -lon : lon)
    }

    /// Whole meters, nil when the file declares an altitude that is not a number or cannot be true.
    static func altitude(_ gps: [String: Any]) -> Int? {
        guard let high = gps[kCGImagePropertyGPSAltitude as String] as? Double else { return nil }
        return ImageFacts.altitude((gps[kCGImagePropertyGPSAltitudeRef as String] as? Int) == 1 ? -high : high)
    }

    /// Colors from ImageIO, for the formats whose header Scandaglio does not read (TIFF, HEIC, AVIF...).
    private static func imageIOColours(_ props: [String: Any]) -> ScandaglioColours? {
        guard let name = props[kCGImagePropertyColorModel as String] as? String else { return nil }
        let depth = (props[kCGImagePropertyDepth as String] as? Int).flatMap { $0 > 0 ? $0 : nil }
        let alpha = props[kCGImagePropertyHasAlpha as String] as? Bool ?? false
        let model: ScandaglioColours.Model
        if props[kCGImagePropertyIsIndexed as String] as? Bool == true {
            model = .indexed
        } else if name == (kCGImagePropertyColorModelRGB as String) {
            model = alpha ? .rgba : .rgb
        } else if name == (kCGImagePropertyColorModelGray as String) {
            model = alpha ? .greyAlpha : .grey
        } else if name == (kCGImagePropertyColorModelCMYK as String) {
            model = .cmyk
        } else if name == (kCGImagePropertyColorModelLab as String) {
            model = .lab
        } else {
            return nil
        }
        return ScandaglioColours(model: model, bitsPerChannel: depth, palette: nil, transparent: alpha)
    }

    /// HDR as Nami's thumbnails see it (headroom or gain map), plus PQ and HLG color spaces.
    /// A RAW file is not HDR here, as in AIV, although Nami renders it with HDR.
    private static func imageIsHDR(source: CGImageSource?, props: [String: Any], ext: String) -> Bool {
        guard let source, !globalVar.HandledRawExtensions.contains(ext) else { return false }
        let info = ImageInfo(nil)
        info.properties = props
        info.ext = ext
        if checkIsHDR(imageInfo: info, imageSource: source) { return true }
        // PQ and HLG need more than 8 bits; the CGImage is not decoded to read its color space.
        guard (props[kCGImagePropertyDepth as String] as? Int ?? 8) > 8,
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary),
              let space = image.colorSpace else { return false }
        return CGColorSpaceUsesITUR_2100TF(space)
    }

    // MARK: Texts

    static func pixelsText(_ size: (Int, Int)?) -> String? {
        guard let (w, h) = size else { return nil }
        let mpx = Double(w) * Double(h) / 1_000_000
        return mpx >= 0.1 ? "\(w) x \(h)\n\(neat(mpx)) Mpx" : "\(w) x \(h)"
    }

    /// As everywhere in Nami, the Finder's way (readableFileSize, ImageProcess.swift).
    static func formatBytes(_ value: Int) -> String {
        readableFileSize(value)
    }

    /// The size, with the bytes beside it. Under 1000 the size is already in bytes.
    static func sizeRow(_ bytes: Int?) -> [ScandaglioRow] {
        guard let bytes else { return [] }
        return [ScandaglioRow(label: ScandaglioText.size, value: formatBytes(bytes), detail: bytes < 1000 ? nil : ImageFacts.bytesText(bytes))]
    }

    /// Frames per second, at most two decimals and no trailing zeros (23,976 gives 23,98).
    static func fpsText(_ fps: Double) -> String {
        decimal((fps * 100).rounded() / 100, maxDigits: 2)
    }

    /// An animation: tenths of a second under a minute, the clock form above.
    static func animationDuration(_ ms: Int) -> String? {
        guard ms > 0 else { return nil }
        if ms < 60_000 { return "\(neat(Double(ms) / 1000)) s" }
        let whole = (ms + 500) / 1000
        let (h, m, s) = (whole / 3600, whole / 60 % 60, whole % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// A video, rounded to the second: 1h 02m 05s, 2m 05s, 5s.
    static func clipDuration(_ ms: Int64) -> String? {
        guard ms > 0 else { return nil }
        let total = Int((Double(ms) / 1000).rounded())
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        if h > 0 { return String(format: "%dh %02dm %02ds", h, m, s) }
        if m > 0 { return String(format: "%dm %02ds", m, s) }
        return String(format: "%ds", s)
    }

    /// Three lines: what a pixel holds, how much, and HDR. Never HDR alone: an HDR image whose
    /// color mode is unknown says RGB, because an HDR image is always in color.
    static func coloursText(_ colours: ScandaglioColours?, hdr: Bool) -> String? {
        let hdrLine = hdr ? "\nHDR" : ""
        guard let colours else { return hdr ? "RGB" + hdrLine : nil }
        let name: String
        switch colours.model {
        case .grey, .greyAlpha: name = ScandaglioText.grayscale
        case .indexed: name = ScandaglioText.indexedColor
        case .rgb: name = "RGB"
        case .rgba: name = "RGBA"
        case .cmyk: name = "CMYK"
        case .lab: name = "Lab"
        }
        let first = colours.bitsPerPixel.map { "\(name) \($0) bit" } ?? name
        var second: [String] = []
        if colours.model == .indexed {
            if let palette = colours.palette {
                second.append(palette == 1 ? ScandaglioText.oneColor : String(format: ScandaglioText.colors, palette))
            }
        } else if let bits = colours.bitsPerChannel {
            second.append(String(format: ScandaglioText.bitsPerChannel, bits))
        }
        // RGBA says it in its name; grey with alpha has the same name as grey, so it is written.
        if colours.transparent && colours.model != .rgba { second.append(ScandaglioText.withTransparency) }
        if second.isEmpty { return first + hdrLine }
        let tail = second.joined(separator: ", ")
        return (colours.model == .indexed ? "\(first)\n(\(tail))" : "\(first)\n\(tail)") + hdrLine
    }

    static func encodingText(_ encoding: ScandaglioEncoding) -> String {
        var parts = [encoding.codec]
        if let bits = encoding.bits { parts.append(bits == 1 ? "1 bit" : String(format: ScandaglioText.bits, bits)) }
        if let chroma = encoding.chroma { parts.append(chroma) }
        if encoding.interlaced {
            parts.append(encoding.codec == "PNG" ? ScandaglioText.interlaced : ScandaglioText.progressive)
        }
        return parts.joined(separator: ", ")
    }

    /// One decimal in the user's format, without a useless ',0'.
    static func neat(_ value: Double) -> String {
        decimal((value * 10).rounded() / 10, maxDigits: 1)
    }

    private static func decimal(_ value: Double, maxDigits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale.current
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = maxDigits
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// Medium date and short time in the user's format: seconds are not needed.
    static func moment(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    static func exifDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: text)
    }
}
