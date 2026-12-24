import Foundation
import ImageIO

/// Groups the ImageIO metadata in the three blocks shown to the user.
enum MetadataBlocks {
    static var exifPrefixes: Set<String> { ["exif", "exifEX", "tiff", "aux"] }
    static var iptcPrefixes: Set<String> { ["photoshop", "Iptc4xmpCore", "Iptc4xmpExt", "dc"] }

    /// Top-level paths present.
    static func topLevelPaths(_ md: CGImageMetadata) -> [String] {
        var out: [String] = []
        CGImageMetadataEnumerateTagsUsingBlock(md, nil, nil) { path, _ in
            out.append(path as String); return true
        }
        return out
    }

    static func prefix(_ path: String) -> String { String(path.split(separator: ":").first ?? "") }

    static func remove(_ md: CGMutableImageMetadata, where test: (String) -> Bool) {
        for p in topLevelPaths(md) where test(p) {
            CGImageMetadataRemoveTagWithPath(md, nil, p as CFString)
        }
    }

    static func removeEXIF(_ md: CGMutableImageMetadata) { remove(md) { exifPrefixes.contains(prefix($0)) } }
    static func removeIPTC(_ md: CGMutableImageMetadata) { remove(md) { iptcPrefixes.contains(prefix($0)) } }
    static func removeXMP(_ md: CGMutableImageMetadata) {
        remove(md) { p in
            let pre = prefix(p)
            return !exifPrefixes.contains(pre) && !iptcPrefixes.contains(pre) && pre != "iio"
        }
    }
    static func removeGPS(_ md: CGMutableImageMetadata) { remove(md) { $0.hasPrefix("exif:GPS") } }

    /// Applies the output settings to the metadata.
    static func apply(_ policy: MetadataPolicy, to md: CGMutableImageMetadata) {
        if !policy.keepEXIF { removeEXIF(md) }
        if !policy.keepIPTC { removeIPTC(md) }
        if !policy.keepXMP { removeXMP(md) }
        if policy.removeGPS { removeGPS(md) }
    }

    static func string(_ md: CGImageMetadata, dict: CFString, key: CFString) -> String? {
        guard let tag = CGImageMetadataCopyTagMatchingImageProperty(md, dict, key),
              let v = CGImageMetadataTagCopyValue(tag) else { return nil }
        if let s = v as? String { return s }
        if let a = v as? [Any] {
            return a.compactMap { item -> String? in
                if let s = item as? String { return s }
                let ref = item as CFTypeRef
                if CFGetTypeID(ref) == CGImageMetadataTagGetTypeID(),
                   let tv = CGImageMetadataTagCopyValue(ref as! CGImageMetadataTag) as? String { return tv }
                return nil
            }.joined(separator: ", ")
        }
        return "\(v)"
    }

    static func set(_ md: CGMutableImageMetadata, dict: CFString, key: CFString, _ value: CFTypeRef) {
        CGImageMetadataSetValueMatchingImageProperty(md, dict, key, value)
    }

    // MARK: Dates

    static func parseDate(_ s: String) -> Date? {
        let formats = ["yyyy:MM:dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ssXXXXX", "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
                       "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd"]
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        for fmt in formats {
            f.dateFormat = fmt
            if let d = f.date(from: s) { return d }
        }
        return nil
    }

    static func exifString(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f.string(from: d)
    }

    static var dateTags: [(CFString, CFString)] { [
        (kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal),
        (kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeDigitized),
        (kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFDateTime)
    ] }
}

extension ActionRunner {
    func metadata(_ step: ActionStep, _ w: inout WorkingImage) throws {
        let md = w.metadata
        switch step.kind {
        case .removeMetadata:
            if step.bool("exif") { MetadataBlocks.removeEXIF(md) }
            if step.bool("iptc") { MetadataBlocks.removeIPTC(md) }
            if step.bool("xmp") { MetadataBlocks.removeXMP(md) }
            if step.bool("colorProfile") { w.stripProfile = true }

        case .removeGPS:
            MetadataBlocks.removeGPS(md)

        case .editIPTC:
            let iptc = kCGImagePropertyIPTCDictionary
            // XMP 'alternative language' fields must be removed before they are written again, otherwise ImageIO hangs.
            let fields: [(String, CFString, String)] = [
                ("title", kCGImagePropertyIPTCObjectName, "dc:title"),
                ("description", kCGImagePropertyIPTCCaptionAbstract, "dc:description"),
                ("copyright", kCGImagePropertyIPTCCopyrightNotice, "dc:rights")
            ]
            for (key, prop, path) in fields where !step.text(key).isEmpty {
                CGImageMetadataRemoveTagWithPath(md, nil, path as CFString)
                MetadataBlocks.set(md, dict: iptc, key: prop, step.text(key) as CFString)
            }
            if !step.text("author").isEmpty {
                CGImageMetadataRemoveTagWithPath(md, nil, "dc:creator" as CFString)
                MetadataBlocks.set(md, dict: iptc, key: kCGImagePropertyIPTCByline, NSArray(array: [step.text("author") as NSString]))
            }
            let newWords = step.text("keywords").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if !newWords.isEmpty {
                var words = newWords
                if step.text("keywordMode") == "add",
                   let existing = MetadataBlocks.string(md, dict: iptc, key: kCGImagePropertyIPTCKeywords) {
                    let old = existing.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    words = old + newWords.filter { !old.contains($0) }
                }
                CGImageMetadataRemoveTagWithPath(md, nil, "dc:subject" as CFString)
                MetadataBlocks.set(md, dict: iptc, key: kCGImagePropertyIPTCKeywords, NSArray(array: words.map { $0 as NSString }))
            }

        case .shiftDate:
            let delta = TimeInterval(step.int("days")) * 86_400 + TimeInterval(step.int("hours")) * 3_600
                + TimeInterval(step.int("minutes")) * 60 + TimeInterval(step.int("seconds"))
            guard delta != 0 else { return }
            for (dict, key) in MetadataBlocks.dateTags {
                if let s = MetadataBlocks.string(md, dict: dict, key: key), let d = MetadataBlocks.parseDate(s) {
                    MetadataBlocks.set(md, dict: dict, key: key, MetadataBlocks.exifString(d.addingTimeInterval(delta)) as CFString)
                }
            }

        case .setResolution:
            let newDPI = step.number("dpi")
            if step.bool("keepPrintSize"), w.dpi > 0, newDPI != w.dpi {
                let f = newDPI / w.dpi
                w.image = kit.resize(w.image, width: max(1, safeInt((Double(w.width) * f).rounded())),
                                     height: max(1, safeInt((Double(w.height) * f).rounded())), filter: .lanczos, linearLight: false)
            }
            w.dpi = newDPI

        default:
            break
        }
    }
}
