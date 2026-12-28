import Foundation
import ImageIO

/// Information on a source file, for the placeholders.
public struct FileContext {
    public var url: URL
    /// Position in the batch, from 0.
    public var index: Int
    public var sourceSize: CGSize
    /// Metadata of the original.
    var metadata: CGImageMetadata?
    /// Reference date for {date}, set when the batch starts.
    public var batchDate: Date

    public init(url: URL, index: Int, sourceSize: CGSize, batchDate: Date = Date()) {
        self.url = url; self.index = index; self.sourceSize = sourceSize; self.batchDate = batchDate; self.metadata = nil
    }

    /// The context of a real file: its size and its metadata are read from the disk. nil when it is not
    /// an image, or when reading it would download it from iCloud.
    public init?(reading url: URL, index: Int = 0, batchDate: Date = Date()) {
        var s = stat()
        guard stat(url.path, &s) == 0, s.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        if VectorImages.handles(url) {
            // The size a vector file has in the chain follows from its proportions: nothing is drawn.
            guard let natural = VectorImages.naturalSize(of: url) else { return nil }
            let size = VectorImages.pixelSize(for: natural, longestSide: VectorImages.inputLongestSide)
            self.init(url: url, index: index, sourceSize: CGSize(width: size.width, height: size.height), metadata: nil, batchDate: batchDate)
            return
        }
        guard let src = try? SourceImage(url: url) else { return nil }
        self.init(url: url, index: index, sourceSize: src.displaySize, metadata: src.metadata, batchDate: batchDate)
    }

    init(url: URL, index: Int, sourceSize: CGSize, metadata: CGImageMetadata?, batchDate: Date) {
        self.url = url; self.index = index; self.sourceSize = sourceSize; self.metadata = metadata; self.batchDate = batchDate
    }
}

/// Builds the names of the output files from the pattern.
///
/// Placeholders (in braces): `{name}`, `{ext}`, `{folder}`, `{width}`, `{height}`, `{outwidth}`, `{outheight}`,
/// `{date}` or `{date:yyyy-MM-dd}`, `{taken}` or `{taken:yyyy-MM-dd}`, `{make}`, `{model}`, `{lens}`, `{iso}`,
/// `{title}`, `{author}`, `{copyright}`, `{keywords}`, `{latitude}`, `{longitude}`.
/// A run of `#` is the counter with leading zeros (`###` = 001). `{{` writes a brace, `\#` a hash.
/// The characters `/ \ :` become `-`, control characters are dropped and the name is kept short enough for every disk.
public struct FileNamer {
    public var counterStart: Int

    public init(counterStart: Int = 1) { self.counterStart = counterStart }

    public static let tokens = ["name", "ext", "folder", "width", "height", "outwidth", "outheight", "date", "taken",
                                "make", "model", "lens", "iso", "title", "author", "copyright", "keywords", "latitude", "longitude"]

    /// Placeholders whose value is inside the original, and not in its name or in the date.
    public static let contentTokens: Set<String> = ["width", "height", "taken", "make", "model", "lens", "iso", "title", "author",
                                                    "copyright", "keywords", "latitude", "longitude"]
    /// Placeholders whose value is known only after the work.
    public static let resultTokens: Set<String> = ["outwidth", "outheight"]

    /// The pieces of a pattern, in order: a placeholder with the text it is written with, or plain text.
    public enum Piece: Hashable, Sendable {
        /// The key of the placeholder, lowercase, and the text between the braces as it is written.
        case token(key: String, body: String)
        case text(String)

        /// The piece as it is written in a pattern.
        public var raw: String {
            switch self {
            case .token(_, let body): return "{\(body)}"
            case .text(let text): return text
            }
        }
    }

    /// Splits a pattern into its pieces. Joined again, their `raw` texts give the pattern back.
    public static func pieces(of pattern: String) -> [Piece] {
        var out: [Piece] = []
        var text = ""
        var chars = Array(pattern)[...]
        func flush() { if !text.isEmpty { out.append(.text(text)); text = "" } }
        while let c = chars.first {
            chars = chars.dropFirst()
            if c == "\\", let n = chars.first, n == "#" || n == "\\" || n == "{" {
                text.append(c); text.append(n); chars = chars.dropFirst(); continue
            }
            if c == "{" {
                if chars.first == "{" { text += "{{"; chars = chars.dropFirst(); continue }
                if let close = chars.firstIndex(of: "}") {
                    let body = String(chars[chars.startIndex..<close])
                    let key = (body.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? "")
                        .trimmingCharacters(in: .whitespaces).lowercased()
                    if tokens.contains(key) {
                        flush()
                        out.append(.token(key: key, body: body))
                        chars = chars[chars.index(after: close)...]
                        continue
                    }
                }
            }
            text.append(c)
        }
        flush()
        return out
    }

    /// The pattern reads something from inside the originals.
    public static func readsContent(_ pattern: String) -> Bool {
        pieces(of: pattern).contains { if case .token(let key, _) = $0 { return contentTokens.contains(key) }; return false }
    }

    /// The pattern with a question mark where the size of the result goes: a name shown before the work.
    public static func hidingResultSizes(_ pattern: String) -> String {
        pieces(of: pattern).map { piece -> String in
            if case .token(let key, _) = piece, resultTokens.contains(key) { return "?" }
            return piece.raw
        }.joined()
    }

    public func expand(_ pattern: String, file: FileContext, outputSize: CGSize, counter: Bool = true) -> String {
        var missing = false
        return expand(pattern, file: file, outputSize: outputSize, counter: counter, missing: &missing)
    }

    /// Like `expand`, but returns nil when a placeholder stays empty.
    public func expandStrict(_ pattern: String, file: FileContext, outputSize: CGSize) -> String? {
        var missing = false
        let s = expand(pattern, file: file, outputSize: outputSize, counter: true, missing: &missing)
        return missing ? nil : s
    }

    func expand(_ pattern: String, file: FileContext, outputSize: CGSize, counter: Bool, missing: inout Bool) -> String {
        var out = ""
        var chars = Array(pattern)[...]
        while let c = chars.first {
            chars = chars.dropFirst()
            if c == "\\", let n = chars.first, n == "#" || n == "\\" || n == "{" {
                out.append(n); chars = chars.dropFirst(); continue
            }
            if c == "{" {
                if chars.first == "{" { out.append("{"); chars = chars.dropFirst(); continue }
                guard let close = chars.firstIndex(of: "}") else { out.append(c); continue }
                let body = String(chars[chars.startIndex..<close])
                chars = chars[chars.index(after: close)...]
                let v = value(for: body, file: file, outputSize: outputSize)
                if v.isEmpty { missing = true }
                out += v
                continue
            }
            if c == "#" && counter {
                var n = 1
                while chars.first == "#" { n += 1; chars = chars.dropFirst() }
                out += FileNamer.counterText(counterStart, index: file.index, digits: n)
                continue
            }
            out.append(c)
        }
        return out
    }

    /// The counter with leading zeros. The digits stop at 20: a longer run of `#` adds nothing.
    static func counterText(_ start: Int, index: Int, digits: Int) -> String {
        let (sum, overflow) = start.addingReportingOverflow(index)
        let v = overflow ? Int.max : sum
        let text = String(v.magnitude)
        let zeros = String(repeating: "0", count: max(0, min(digits, 20) - text.count))
        return (v < 0 ? "-" : "") + zeros + text
    }

    func value(for body: String, file: FileContext, outputSize: CGSize) -> String {
        let parts = body.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        // Empty braces are not a placeholder: they are written as they are.
        guard let first = parts.first else { return "{\(body)}" }
        let key = first.trimmingCharacters(in: .whitespaces).lowercased()
        let arg = parts.count > 1 && !parts[1].isEmpty ? parts[1] : nil
        let md = file.metadata
        func meta(_ dict: CFString, _ k: CFString) -> String {
            guard let md = md else { return "" }
            return MetadataBlocks.string(md, dict: dict, key: k) ?? ""
        }
        func format(_ d: Date, _ f: String?) -> String {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = f ?? "yyyy-MM-dd"
            return df.string(from: d)
        }
        switch key {
        case "name": return file.url.deletingPathExtension().lastPathComponent
        case "ext": return file.url.pathExtension
        case "folder": return file.url.deletingLastPathComponent().lastPathComponent
        case "width": return String(Int(file.sourceSize.width))
        case "height": return String(Int(file.sourceSize.height))
        case "outwidth": return String(Int(outputSize.width))
        case "outheight": return String(Int(outputSize.height))
        case "date": return format(file.batchDate, arg)
        case "taken":
            let s = meta(kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal)
            guard let d = MetadataBlocks.parseDate(s) else { return "" }
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.timeZone = TimeZone(secondsFromGMT: 0)
            df.dateFormat = arg ?? "yyyy-MM-dd"
            return df.string(from: d)
        case "make": return meta(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFMake)
        case "model": return meta(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFModel)
        case "lens": return meta(kCGImagePropertyExifDictionary, kCGImagePropertyExifLensModel)
        case "iso": return meta(kCGImagePropertyExifDictionary, kCGImagePropertyExifISOSpeedRatings)
        case "title": return meta(kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCObjectName)
        case "author": return meta(kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCByline)
        case "copyright": return meta(kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCCopyrightNotice)
        case "keywords": return meta(kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCKeywords)
        case "latitude", "longitude":
            let isLat = key == "latitude"
            let v = meta(kCGImagePropertyGPSDictionary, isLat ? kCGImagePropertyGPSLatitude : kCGImagePropertyGPSLongitude)
            guard let n = Double(v) ?? Self.parseXMPCoordinate(v) else { return "" }
            let ref = meta(kCGImagePropertyGPSDictionary, isLat ? kCGImagePropertyGPSLatitudeRef : kCGImagePropertyGPSLongitudeRef)
            let signed = (ref == "S" || ref == "W") ? -abs(n) : n
            return String(format: "%.6f", signed)
        default: return "{\(body)}"
        }
    }

    /// XMP coordinates such as '44,30.0N'.
    static func parseXMPCoordinate(_ s: String) -> Double? {
        var t = s.trimmingCharacters(in: .whitespaces)
        guard let last = t.last else { return nil }
        var sign = 1.0
        if "NSEW".contains(last) { sign = (last == "S" || last == "W") ? -1 : 1; t.removeLast() }
        let parts = t.split(separator: ",").compactMap { Double($0) }
        guard let deg = parts.first else { return nil }
        let minutes = parts.count > 1 ? parts[1] : 0
        let seconds = parts.count > 2 ? parts[2] : 0
        return sign * (deg + minutes / 60 + seconds / 3600)
    }

    /// Longest file name written, in UTF-8 bytes: every disk takes 255, and the rest is room for
    /// the `_1`, `_2`... added when a name is taken.
    static let maxNameBytes = 240

    /// A name without the characters a file name cannot hold: `/ \ :` become `-`, line breaks and tabs
    /// a space, the other control characters (metadata can contain them) are dropped.
    static func cleaned(_ name: String) -> String {
        var out = ""
        for ch in name {
            if "/\\:".contains(ch) { out.append("-"); continue }
            if ch.isNewline || ch == "\t" { out.append(" "); continue }
            if ch.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) { continue }
            out.append(ch)
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// Cuts a name at a whole character so that it fits in `bytes` UTF-8 bytes.
    static func limited(_ name: String, toBytes bytes: Int) -> String {
        var out = name
        while out.utf8.count > max(bytes, 1) { out.removeLast() }
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// Full name with its extension, cleaned up and with the chosen letter case.
    public func fileName(pattern: String, file: FileContext, outputSize: CGSize, ext: String, letterCase: LetterCase) -> String {
        var base = FileNamer.cleaned(expand(pattern, file: file, outputSize: outputSize))
        if base.isEmpty || base == "." || base == ".." { base = FileNamer.cleaned(file.url.deletingPathExtension().lastPathComponent) }
        if base.isEmpty || base == "." || base == ".." { base = "image" }
        var e = ext
        switch letterCase {
        case .unchanged: break
        case .allLowercase: base = base.lowercased(); e = e.lowercased()
        case .allUppercase: base = base.uppercased(); e = e.uppercased()
        case .nameLowercase: base = base.lowercased()
        case .nameUppercase: base = base.uppercased()
        case .extensionLowercase: e = e.lowercased()
        case .extensionUppercase: e = e.uppercased()
        case .capitalizeWords: base = base.capitalized
        }
        base = FileNamer.limited(base, toBytes: FileNamer.maxNameBytes - (e.isEmpty ? 0 : e.utf8.count + 1))
        if base.isEmpty { base = "image" }
        return e.isEmpty ? base : base + "." + e
    }
}
