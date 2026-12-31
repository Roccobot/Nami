//
//  SVGDocument.swift
//  Nami
//
//  A vector file (SVG or Illustrator) read once: its bytes, its size and who draws it.
//

import AppKit
#if canImport(NamiConvertCore)
import NamiConvertCore
#endif

/// Shared by the grid, the large view and the preloads. The bytes are read and scanned once per
/// version of the file; AppKit's drawings are parsed on demand and lent to one thread at a time.
final class SVGDocument {
    enum Engine { case appKit, webKit }

    let url: URL
    /// Path, modification date and length: a file saved again is a new document. Then the artboard,
    /// after the first one.
    let key: String
    /// The artboard drawn, from 0, and how many the file has: an Illustrator file is a PDF with a
    /// page for each.
    let artboard: Int
    let artboardCount: Int
    /// The bytes to draw; empty for an Illustrator file, which AppKit opens by itself.
    let data: Data
    /// The size of the drawing in points, as `NSImage` gives it.
    let size: NSSize
    let engine: Engine
    /// Filters read around the part being drawn, so bands of one drawing would repeat their work.
    let hasFilters: Bool
    /// True for a file whose `<use>` copies multiply beyond what AppKit can hold: it would take
    /// gigabytes of memory, with no way to stop it. WebKit draws it in a process that can be ended.
    let isTooLargeForAppKit: Bool
    /// True for a file that may keep AppKit busy for long: its thumbnail waits in a queue apart, and
    /// never holds up those of the simple files.
    let isHeavy: Bool
    /// How many copies of the parsed drawing are kept while a large view shows the file, one for
    /// each thread that draws a part of it: fewer as the file grows, down to one.
    let maxCopies: Int

    /// The name of the artboard as the file says it, read when it is first asked for. Not for the
    /// main thread: it may take the reading of the whole file.
    var artboardName: String? {
        nameLock.lock(); defer { nameLock.unlock() }
        if let nameRead { return nameRead.isEmpty ? nil : nameRead }
        let name = ArtboardName.read(data)
        nameRead = name ?? ""
        return name
    }
    private let nameLock = NSLock()
    private var nameRead: String?

    private let lock = NSLock()
    private var idleReps: [NSImageRep] = []
    /// How many large views show the file. With none, one copy of the drawing is enough.
    private var viewers = 0
    /// When the drawings under way started.
    private var drawings: [Int: Date] = [:]
    private var drawingSerial = 0

    /// What the cache counts for the file: its bytes, and the one copy of the drawing that it keeps
    /// when no large view shows it.
    private let cost: Int

    /// `weight` is the memory that a parsed copy takes, in bytes.
    private init(url: URL, key: String, artboard: Int = 0, artboardCount: Int = 1, data: Data, size: NSSize, engine: Engine,
                 firstRep: NSImageRep?, weight: Int, isTooLarge: Bool = false) {
        self.url = url
        self.key = key
        self.artboard = artboard
        self.artboardCount = artboardCount
        self.data = data
        self.size = size
        self.engine = engine
        isTooLargeForAppKit = isTooLarge
        maxCopies = max(1, min(data.count > 1_000_000 ? 4 : 8, Self.memoryOfCopies / max(weight, 1)))
        cost = data.count + (isTooLarge ? 0 : weight)
        hasFilters = data.range(of: Data("<filter".utf8)) != nil || data.range(of: Data(":filter".utf8)) != nil
        // An Illustrator file has no data, and its weight is its length
        isHeavy = hasFilters || (data.isEmpty ? weight : data.count) > 2_000_000 || weight >= 10_000 * Self.elementWeight
        if let firstRep { idleReps = [firstRep] }
    }

    private static let cache: NSCache<NSString, SVGDocument> = {
        let cache = NSCache<NSString, SVGDocument>()
        cache.countLimit = 64
        // A drawing with 100,000 elements takes about 110 MB, and the large view keeps it with its
        // six neighbors
        cache.totalCostLimit = Int(min(ProcessInfo.processInfo.physicalMemory / 16, 1 << 30))
        return cache
    }()

    /// The memory that the parsed copies of one file may take together, unless one takes more.
    private static let memoryOfCopies = 200 * 1024 * 1024

    /// SVG, SVG kept with gzip, and Illustrator.
    static let extensions: Set<String> = ["svg", "svgz", "ai"]

    static func handles(_ url: URL) -> Bool { extensions.contains(url.pathExtension.lowercased()) }

    private static func isIllustrator(_ url: URL) -> Bool { url.pathExtension.lowercased() == "ai" }

    private static func key(for url: URL, artboard: Int) -> String {
        var fresh = url
        fresh.removeAllCachedResourceValues()
        let values = try? fresh.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let version = "\(url.path)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(values?.fileSize ?? 0)"
        return artboard == 0 ? version : "\(version)|\(artboard)"
    }

    /// False once the file has been saved again after this reading.
    var isCurrent: Bool { Self.key(for: url, artboard: artboard) == key }

    /// The document if it was already read, without touching the bytes: safe on the main thread.
    static func cached(_ url: URL, artboard: Int = 0) -> SVGDocument? {
        cache.object(forKey: key(for: url, artboard: artboard) as NSString)
    }

    /// Reads the file, or returns it from the cache. Not for the main thread: a large file takes time.
    static func load(_ url: URL, artboard: Int = 0) -> SVGDocument? {
        let key = key(for: url, artboard: artboard)
        if let document = cache.object(forKey: key as NSString) { return document }
        guard let document = read(url, artboard: artboard, key: key) else { return nil }
        cache.setObject(document, forKey: key as NSString, cost: max(document.cost, 1024))
        return document
    }

    private static func read(_ url: URL, artboard: Int, key: String) -> SVGDocument? {
        if isIllustrator(url) {
            guard let image = NSImage(contentsOf: url), let rep = image.representations.first else { return nil }
            var size = image.size, count = 1
            if let pages = rep as? NSPDFImageRep {
                count = max(1, pages.pageCount)
                guard artboard < count else { return nil }
                if artboard > 0 {
                    pages.currentPage = artboard
                    size = pages.bounds.size
                }
            }
            guard isDrawable(size) else { return nil }
            // Every copy keeps the whole file
            let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            return SVGDocument(url: url, key: key, artboard: artboard, artboardCount: count, data: Data(), size: size, engine: .appKit,
                               firstRep: rep, weight: bytes)
        }
        guard artboard == 0, let bytes = contents(of: url) else { return nil }
        let data = svgDataForNativeRendering(bytes)
        let declared = headerSize(data).flatMap { isDrawable($0) ? $0 : nil }
        let elements = SVGElementCounter.elements(in: data, upTo: maxElements)
        func document(_ size: NSSize, _ engine: Engine, _ rep: NSImageRep?) -> SVGDocument {
            SVGDocument(url: url, key: key, data: data, size: size, engine: engine, firstRep: rep,
                        weight: elements * elementWeight, isTooLarge: elements >= maxElements)
        }
        if elements >= maxElements { return declared.map { document($0, .webKit, nil) } }
        if SVGTextRenderer.needsWebKit(data), let size = declared ?? NSImage(data: data)?.size, isDrawable(size) {
            return document(size, .webKit, nil)
        }
        if let image = NSImage(data: data), let rep = image.representations.first, isDrawable(image.size) {
            return document(image.size, .appKit, rep)
        }
        // AppKit refuses some valid files, such as one with an embedded photo over 10 MB.
        return declared.map { document($0, .webKit, nil) }
    }

    /// The bytes of the SVG in a file, taken out of the gzip of an SVGZ. A file is what it holds: one
    /// with the wrong extension opens all the same.
    private static func contents(of url: URL) -> Data? {
        guard let bytes = try? Data(contentsOf: url) else { return nil }
        return Gzip.isGzip(bytes) ? Gzip.inflate(bytes) : bytes
    }

    /// AppKit needs about a kilobyte for each element, copies included.
    private static let elementWeight = 1024
    /// From this many elements on, a file with copies is too large for AppKit.
    static var maxElements = 1_000_000

    /// Sizes out of this range are mistakes, and the percentages and the products made of them
    /// would not fit in an Int.
    private static func isDrawable(_ size: NSSize) -> Bool {
        let range = 0.001...10_000_000
        return range.contains(size.width) && range.contains(size.height)
    }

    /// Runs `body` with a representation no other thread is using, parsing a new one if needed.
    func withRepresentation<T>(_ body: (NSImageRep) -> T) -> T? {
        guard !isTooLargeForAppKit else { return nil }
        lock.lock()
        let idle = idleReps.popLast()
        lock.unlock()
        guard let rep = idle ?? makeRepresentation() else { return nil }
        defer {
            lock.lock()
            if idleReps.count < (viewers > 0 ? maxCopies : 1) { idleReps.append(rep) }
            lock.unlock()
        }
        return body(rep)
    }

    /// A large view shows the file: the copies made to draw it are kept, up to `maxCopies`.
    func beginShowing() {
        lock.lock(); viewers += 1; lock.unlock()
    }

    /// The large view shows it no more: all the copies but one are freed, away from the main thread.
    func endShowing() {
        lock.lock(); viewers -= 1; lock.unlock()
        DispatchQueue.global(qos: .utility).async { self.freeCopies() }
    }

    private func freeCopies() {
        var unused: [NSImageRep] = []
        lock.lock()
        if viewers == 0 && idleReps.count > 1 {
            unused = idleReps
            idleReps = [unused.removeFirst()]
        }
        lock.unlock()
        // Freeing them takes time: not while the lock is held
        withExtendedLifetime(unused) {}
    }

    private func makeRepresentation() -> NSImageRep? {
        let rep = (data.isEmpty ? NSImage(contentsOf: url) : NSImage(data: data))?.representations.first
        if artboard > 0 { (rep as? NSPDFImageRep)?.currentPage = artboard }
        return rep
    }

    /// AppKit cannot be interrupted, and some files keep it busy for minutes: while a drawing has
    /// been running this long, no other one of the same file starts.
    static var longestDrawing: TimeInterval = 10

    /// Announces a drawing; nil if the file has to be left alone.
    func beginDrawing() -> Int? {
        guard !isTooLargeForAppKit else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard !isHeld else { return nil }
        drawingSerial += 1
        drawings[drawingSerial] = Date()
        return drawingSerial
    }

    func endDrawing(_ ticket: Int) {
        lock.lock(); drawings[ticket] = nil; lock.unlock()
    }

    /// True while a drawing that takes too long keeps the others from starting.
    var isBusy: Bool {
        lock.lock(); defer { lock.unlock() }
        return isHeld
    }

    private var isHeld: Bool {
        drawings.values.min().map { -$0.timeIntervalSinceNow > Self.longestDrawing } ?? false
    }

    // MARK: Size

    /// The size of a file in points without parsing it whole: the root tag is enough for nearly
    /// every SVG, and the others are read, once.
    static func size(of url: URL) -> NSSize? {
        if let document = cached(url) { return document.size }
        if !isIllustrator(url), let file = try? FileHandle(forReadingFrom: url) {
            defer { try? file.close() }
            if var head = try? file.read(upToCount: headerLength) {
                // The start of a gzip can't be read by itself
                if Gzip.isGzip(head) { head = contents(of: url) ?? head }
                if let size = headerSize(head), isDrawable(size) { return size }
            }
        }
        return load(url)?.size
    }

    private static let headerLength = 65_536

    /// The size declared by the root tag, with the rule `NSImage` follows: a percentage is a share
    /// of the side of `viewBox`, and the whole side takes the place of a `width` or `height` that
    /// is missing, zero or negative. Nil for what this reader does not know (entities, UTF-16).
    static func headerSize(_ data: Data) -> NSSize? {
        guard let root = rootAttributes(data) else { return nil }
        let box = root["viewBox"].map { value in
            value.split(whereSeparator: { $0 == "," || $0.isWhitespace }).compactMap { Double($0) }
        }
        func side(_ name: String, _ boxIndex: Int) -> Double? {
            let whole = box.flatMap { $0.count == 4 ? $0[boxIndex] : nil }
            guard var value = root[name]?.trimmingCharacters(in: .whitespacesAndNewlines) else { return whole }
            let isShare = value.hasSuffix("%")
            if isShare { value.removeLast() }
            guard let length = length(value) else { return nil }
            if length <= 0 { return whole }
            return isShare ? whole.map { $0 * length / 100 } : length
        }
        guard let width = side("width", 2), let height = side("height", 3) else { return nil }
        return NSSize(width: width, height: height)
    }

    /// A length in points: `NSImage` converts millimeters, centimeters and inches, and takes the
    /// number as it is with any other unit.
    private static func length(_ text: String) -> Double? {
        // The 'e' of an exponent may be that of 'em'
        var digits = text.prefix { "0123456789.+-eE".contains($0) }
        while !digits.isEmpty, Double(digits) == nil { digits.removeLast() }
        guard let number = Double(digits), number.isFinite else { return nil }
        switch text[digits.endIndex...].trimmingCharacters(in: .whitespaces).lowercased() {
        case "", "px", "pt", "pc", "em", "rem", "ex", "ch", "q", "vw", "vh", "vmin", "vmax": return number
        case "mm": return number * 72 / 25.4
        case "cm": return number * 720 / 25.4
        case "in": return number * 72
        default: return nil
        }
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

/// Counts the elements of a file with every copy made by `<use>` written out.
private final class SVGElementCounter: NSObject, XMLParserDelegate {
    /// What an element with an `id` holds: its own elements, and the ones it copies.
    private struct Part {
        var elements = 0
        var copies: [String] = []
    }

    private static let root = ""
    /// Copies of copies beyond this depth are not followed: no drawing needs them, and every level
    /// takes some of the stack.
    private static let maxDepth = 500
    private var parts = [root: Part()]
    /// Whether each open element started a part.
    private var open: [Bool] = []
    private var names = [root]

    /// The count, or `limit` if it is not lower. A file that copies nothing never reaches it: what
    /// it has written out AppKit can hold.
    static func elements(in data: Data, upTo limit: Int) -> Int {
        guard ["<use", ":use"].contains(where: { data.range(of: Data($0.utf8)) != nil }) else {
            return tags(in: data, upTo: limit - 1)
        }
        let counter = SVGElementCounter()
        let parser = XMLParser(data: data)
        parser.delegate = counter
        parser.parse()
        var totals: [String: Int] = [:]
        // A part that copies itself is an error, and is not drawn
        var pending: Set<String> = []
        func total(_ name: String) -> Int {
            if let known = totals[name] { return known }
            guard pending.count < maxDepth else { return limit }
            guard let part = counter.parts[name], pending.insert(name).inserted else { return 0 }
            var sum = part.elements
            for copy in part.copies where sum < limit { sum += total(copy) }
            pending.remove(name)
            totals[name] = min(sum, limit)
            return min(sum, limit)
        }
        return total(root)
    }

    /// The opening tags of a file that copies nothing, without parsing it.
    private static func tags(in data: Data, upTo limit: Int) -> Int {
        data.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress else { return 0 }
            let end = start + bytes.count
            var count = 0
            var next = start
            while count < limit, let tag = memchr(next, 0x3C /* < */, end - next) {
                next = UnsafeRawPointer(tag) + 1
                guard next < end else { break }
                // Not a closing tag, a comment or an instruction
                if ![0x2F, 0x21, 0x3F].contains(next.load(as: UInt8.self)) { count += 1 }
            }
            return count
        }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        if let id = attributes["id"], !id.isEmpty, parts[id] == nil {
            // An element with an `id` is a part of the one around it
            parts[names[names.count - 1]]?.copies.append(id)
            parts[id] = Part()
            names.append(id)
            open.append(true)
        } else {
            open.append(false)
        }
        let part = names[names.count - 1]
        parts[part]?.elements += 1
        if name == "use" || name.hasSuffix(":use"), let link = attributes["href"] ?? attributes["xlink:href"], link.hasPrefix("#") {
            parts[part]?.copies.append(String(link.dropFirst()))
        }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if open.popLast() == true { names.removeLast() }
    }
}
