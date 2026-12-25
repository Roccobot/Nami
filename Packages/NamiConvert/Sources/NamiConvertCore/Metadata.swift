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
    /// The place names of IPTC: city, state, country, and the place inside the city.
    static var placePaths: [String] { [
        "photoshop:City", "photoshop:State", "photoshop:Country", "Iptc4xmpCore:Location", "Iptc4xmpCore:CountryCode",
        "Iptc4xmpExt:LocationCreated", "Iptc4xmpExt:LocationShown"
    ] }

    /// Removes where the picture was taken: the GPS tags of EXIF, the place names of IPTC and, in the
    /// tags of any maker and at any depth, whatever is named as a GPS value, a latitude or a longitude.
    static func removeGPS(_ md: CGMutableImageMetadata) {
        var paths = placePaths
        CGImageMetadataEnumerateTagsUsingBlock(md, nil, [kCGImageMetadataEnumerateRecursively: true] as CFDictionary) { path, tag in
            let name = (CGImageMetadataTagCopyName(tag) as String? ?? "").lowercased()
            if name.hasPrefix("gps") || name.contains("latitude") || name.contains("longitude") { paths.append(path as String) }
            return true
        }
        for p in paths { CGImageMetadataRemoveTagWithPath(md, nil, p as CFString) }
    }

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

    /// The dates XMP and IPTC keep next to those of EXIF.
    static var datePaths: [String] { ["xmp:CreateDate", "xmp:ModifyDate", "photoshop:DateCreated"] }

    /// A date as EXIF and XMP write it, read as the time on the clock it shows: a time zone at the
    /// end says where that clock is, and does not move it.
    struct WrittenDate {
        /// The time on the clock, kept as if it were UTC.
        var clock: Date
        var dateSeparator: String
        /// `T` or a space; nil for a date alone.
        var timeSeparator: String?
        var hasSeconds: Bool
        /// The fraction of a second and the time zone, as written.
        var fraction: String
        var zone: String

        private static let form = try! NSRegularExpression(
            pattern: #"^(\d{4})([:-])(\d{2})[:-](\d{2})(?:([T ])(\d{2}):(\d{2})(?::(\d{2})(\.\d+)?)?)?(Z|[+-]\d{2}(?::?\d{2})?)?$"#)
        private static var calendar: Calendar {
            var c = Calendar(identifier: .gregorian)
            c.timeZone = TimeZone(secondsFromGMT: 0)!
            return c
        }

        init?(_ s: String) {
            guard let m = Self.form.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
            func part(_ i: Int) -> String? { Range(m.range(at: i), in: s).map { String(s[$0]) } }
            func number(_ i: Int) -> Int { part(i).flatMap { Int($0) } ?? 0 }
            var c = DateComponents()
            c.year = number(1); c.month = number(3); c.day = number(4)
            c.hour = number(6); c.minute = number(7); c.second = number(8)
            guard (1...12).contains(number(3)), (1...31).contains(number(4)), number(6) < 24, number(7) < 60, number(8) < 60,
                  let date = Self.calendar.date(from: c) else { return nil }
            clock = date
            dateSeparator = part(2) ?? ":"
            timeSeparator = part(5)
            hasSeconds = part(8) != nil
            fraction = part(9) ?? ""
            zone = part(10) ?? ""
        }

        /// The date moved by `delta` seconds, in the form it was written in.
        func text(movedBy delta: TimeInterval) -> String {
            let c = Self.calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: clock.addingTimeInterval(delta))
            func two(_ v: Int?) -> String { String(format: "%02d", v ?? 0) }
            var out = String(format: "%04d", c.year ?? 0) + dateSeparator + two(c.month) + dateSeparator + two(c.day)
            if let t = timeSeparator {
                out += t + two(c.hour) + ":" + two(c.minute)
                if hasSeconds { out += ":" + two(c.second) + fraction }
            }
            return out + zone
        }
    }

    /// A date in one of the forms EXIF and XMP use, moved by `delta` seconds on the clock it shows.
    /// Nil for a text that is not such a date.
    static func shifted(_ s: String, by delta: TimeInterval) -> String? { WrittenDate(s)?.text(movedBy: delta) }
}

extension ActionRunner {
    func metadata(_ step: ActionStep, _ w: inout WorkingImage) throws {
        let md = w.metadata
        switch step.kind {
        case .removeMetadata:
            if step.bool("exif") { MetadataBlocks.removeEXIF(md) }
            if step.bool("iptc") { MetadataBlocks.removeIPTC(md) }
            if step.bool("xmp") { MetadataBlocks.removeXMP(md) }
            if step.bool("colorProfile") {
                // The last of the steps on the profile wins: a conversion asked before is dropped.
                w.stripProfile = true
                w.outputColorSpace = nil
            }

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
            // Every date is read before any is written: two names can stand for one tag.
            let exif = MetadataBlocks.dateTags.map { MetadataBlocks.string(md, dict: $0.0, key: $0.1).flatMap { MetadataBlocks.WrittenDate($0) } }
            let others = MetadataBlocks.datePaths.map { path in
                (CGImageMetadataCopyStringValueWithPath(md, nil, path as CFString) as String?).flatMap { MetadataBlocks.WrittenDate($0) }
            }
            for ((dict, key), date) in zip(MetadataBlocks.dateTags, exif) {
                guard let date = date else { continue }
                MetadataBlocks.set(md, dict: dict, key: key, MetadataBlocks.exifString(date.clock.addingTimeInterval(delta)) as CFString)
            }
            for (path, date) in zip(MetadataBlocks.datePaths, others) {
                guard let date = date else { continue }
                CGImageMetadataSetValueWithPath(md, nil, path as CFString, date.text(movedBy: delta) as CFString)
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
