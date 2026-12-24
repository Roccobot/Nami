//
//  SVGDocument.swift
//  Nami
//
//  A vector file (SVG or Illustrator) read once: its bytes, its size and who draws it.
//

import AppKit

/// Shared by the grid, the large view and the preloads. The bytes are read and scanned once per
/// version of the file; AppKit's drawings are parsed on demand and lent to one thread at a time.
final class SVGDocument {
    enum Engine { case appKit, webKit }

    let url: URL
    /// Path, modification date and length: a file saved again is a new document.
    let key: String
    /// The bytes to draw; empty for an Illustrator file, which AppKit opens by itself.
    let data: Data
    /// The size of the drawing in points, as `NSImage` gives it.
    let size: NSSize
    let engine: Engine
    /// Filters read around the part being drawn, so bands of one drawing would repeat their work.
    let hasFilters: Bool

    private let lock = NSLock()
    private var idleReps: [NSImageRep] = []

    private init(url: URL, key: String, data: Data, size: NSSize, engine: Engine, firstRep: NSImageRep?) {
        self.url = url
        self.key = key
        self.data = data
        self.size = size
        self.engine = engine
        hasFilters = data.range(of: Data("<filter".utf8)) != nil || data.range(of: Data(":filter".utf8)) != nil
        if let firstRep { idleReps = [firstRep] }
    }

    private static let cache: NSCache<NSString, SVGDocument> = {
        let cache = NSCache<NSString, SVGDocument>()
        cache.countLimit = 64
        cache.totalCostLimit = 128 * 1024 * 1024
        return cache
    }()

    static func handles(_ url: URL) -> Bool {
        ["svg", "ai"].contains(url.pathExtension.lowercased())
    }

    private static func key(for url: URL) -> String {
        var fresh = url
        fresh.removeAllCachedResourceValues()
        let values = try? fresh.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        return "\(url.path)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(values?.fileSize ?? 0)"
    }

    /// The document if it was already read, without touching the bytes: safe on the main thread.
    static func cached(_ url: URL) -> SVGDocument? {
        cache.object(forKey: key(for: url) as NSString)
    }

    /// Reads the file, or returns it from the cache. Not for the main thread: a large file takes time.
    static func load(_ url: URL) -> SVGDocument? {
        let key = key(for: url)
        if let document = cache.object(forKey: key as NSString) { return document }
        guard let document = read(url, key: key) else { return nil }
        cache.setObject(document, forKey: key as NSString, cost: max(document.data.count, 1024))
        return document
    }

    private static func read(_ url: URL, key: String) -> SVGDocument? {
        if url.pathExtension.lowercased() != "svg" {
            guard let image = NSImage(contentsOf: url), let rep = image.representations.first,
                  isDrawable(image.size) else { return nil }
            return SVGDocument(url: url, key: key, data: Data(), size: image.size, engine: .appKit, firstRep: rep)
        }
        guard let bytes = try? Data(contentsOf: url) else { return nil }
        let data = svgDataForNativeRendering(bytes)
        let declared = headerSize(data)
        if SVGTextRenderer.needsWebKit(data), let size = declared ?? NSImage(data: data)?.size, isDrawable(size) {
            return SVGDocument(url: url, key: key, data: data, size: size, engine: .webKit, firstRep: nil)
        }
        if let image = NSImage(data: data), let rep = image.representations.first, isDrawable(image.size) {
            return SVGDocument(url: url, key: key, data: data, size: image.size, engine: .appKit, firstRep: rep)
        }
        // AppKit refuses some valid files, such as one with an embedded photo over 10 MB.
        guard let size = declared, isDrawable(size) else { return nil }
        return SVGDocument(url: url, key: key, data: data, size: size, engine: .webKit, firstRep: nil)
    }

    private static func isDrawable(_ size: NSSize) -> Bool {
        size.width.isFinite && size.height.isFinite && size.width > 0 && size.height > 0
    }

    /// Runs `body` with a representation no other thread is using, parsing a new one if needed.
    func withRepresentation<T>(_ body: (NSImageRep) -> T) -> T? {
        lock.lock()
        let idle = idleReps.popLast()
        lock.unlock()
        guard let rep = idle ?? makeRepresentation() else { return nil }
        defer {
            lock.lock()
            if idleReps.count < (data.count > 1_000_000 ? 4 : 8) { idleReps.append(rep) }
            lock.unlock()
        }
        return body(rep)
    }

    private func makeRepresentation() -> NSImageRep? {
        (data.isEmpty ? NSImage(contentsOf: url) : NSImage(data: data))?.representations.first
    }

    // MARK: Size

    /// The size of a file in points without parsing it whole: the root tag is enough for nearly
    /// every SVG, and `NSImage` answers for the others.
    static func size(of url: URL) -> NSSize? {
        if let document = cached(url) { return document.size }
        if url.pathExtension.lowercased() == "svg", let file = try? FileHandle(forReadingFrom: url) {
            defer { try? file.close() }
            if let head = try? file.read(upToCount: headerLength), let size = headerSize(head), isDrawable(size) {
                return size
            }
        }
        guard let size = NSImage(contentsOf: url)?.size, isDrawable(size) else { return nil }
        return size
    }

    private static let headerLength = 65_536

    /// The size declared by the root tag, with the rule `NSImage` follows: `width` and `height` as
    /// plain numbers, `px` or `pt`, each one replaced by the side of `viewBox` when it is missing
    /// or a percentage. Nil for anything else (other units, entities, UTF-16).
    static func headerSize(_ data: Data) -> NSSize? {
        guard let root = rootAttributes(data) else { return nil }
        let box = root["viewBox"].map { value in
            value.split(whereSeparator: { $0 == "," || $0.isWhitespace }).compactMap { Double($0) }
        }
        func side(_ name: String, _ boxIndex: Int) -> Double? {
            if let value = root[name]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.hasSuffix("%") {
                let number = value.hasSuffix("px") || value.hasSuffix("pt") ? String(value.dropLast(2)) : value
                return Double(number)
            }
            guard let box, box.count == 4 else { return nil }
            return box[boxIndex]
        }
        guard let width = side("width", 2), let height = side("height", 3) else { return nil }
        return NSSize(width: width, height: height)
    }

    /// `width`, `height` and `viewBox` of the root `<svg>` tag, or nil if the file starts with
    /// something else.
    private static func rootAttributes(_ data: Data) -> [String: String]? {
        let bytes = [UInt8](data.prefix(headerLength))
        guard !bytes.prefix(4).contains(0) else { return nil }
        let quotes = [UInt8(ascii: "\""), UInt8(ascii: "'")]
        var i = 0
        func isSpace(_ byte: UInt8) -> Bool { byte == 32 || (9...13).contains(byte) }
        func starts(_ text: String) -> Bool { bytes[i...].starts(with: text.utf8) }
        func skip(past text: String) -> Bool {
            while i < bytes.count {
                if starts(text) { i += text.utf8.count; return true }
                i += 1
            }
            return false
        }
        // A document type may hold declarations between square brackets.
        func skipDocumentType() {
            var depth = 0, quote: UInt8 = 0
            while i < bytes.count {
                let byte = bytes[i]
                i += 1
                if quote != 0 {
                    if byte == quote { quote = 0 }
                } else if quotes.contains(byte) {
                    quote = byte
                } else if byte == UInt8(ascii: "[") {
                    depth += 1
                } else if byte == UInt8(ascii: "]") {
                    depth -= 1
                } else if byte == UInt8(ascii: ">"), depth == 0 {
                    return
                }
            }
        }
        while true {
            guard let open = bytes[i...].firstIndex(of: UInt8(ascii: "<")) else { return nil }
            i = open
            if starts("<?") {
                guard skip(past: "?>") else { return nil }
            } else if starts("<!--") {
                guard skip(past: "-->") else { return nil }
            } else if starts("<!") {
                skipDocumentType()
            } else {
                break
            }
        }
        i += 1
        func name() -> String {
            let start = i
            while i < bytes.count, !isSpace(bytes[i]), !"=>/".utf8.contains(bytes[i]) { i += 1 }
            return String(decoding: bytes[start..<i], as: UTF8.self)
        }
        guard name().split(separator: ":").last == "svg" else { return nil }
        var result: [String: String] = [:]
        while i < bytes.count {
            while i < bytes.count, isSpace(bytes[i]) { i += 1 }
            guard i < bytes.count else { return nil }
            if bytes[i] == UInt8(ascii: ">") || bytes[i] == UInt8(ascii: "/") { return result }
            let attribute = name()
            while i < bytes.count, isSpace(bytes[i]) || bytes[i] == UInt8(ascii: "=") { i += 1 }
            guard !attribute.isEmpty, i < bytes.count, quotes.contains(bytes[i]),
                  let end = bytes[(i + 1)...].firstIndex(of: bytes[i]) else { return nil }
            if ["width", "height", "viewBox"].contains(attribute) {
                let value = String(decoding: bytes[(i + 1)..<end], as: UTF8.self)
                guard !value.contains("&") else { return nil }
                result[attribute] = value
            }
            i = end + 1
        }
        return nil
    }
}
