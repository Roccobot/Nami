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
    /// True for a file whose `<use>` copies multiply beyond what AppKit can hold: it would take
    /// gigabytes of memory, with no way to stop it. WebKit draws it in a process that can be ended.
    let isTooLargeForAppKit: Bool

    private let lock = NSLock()
    private var idleReps: [NSImageRep] = []
    /// When the drawings under way started.
    private var drawings: [Int: Date] = [:]
    private var drawingSerial = 0

    private init(url: URL, key: String, data: Data, size: NSSize, engine: Engine, firstRep: NSImageRep?, isTooLarge: Bool = false) {
        self.url = url
        self.key = key
        self.data = data
        self.size = size
        self.engine = engine
        isTooLargeForAppKit = isTooLarge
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
        let declared = SVGHeader.size(data)
        if SVGUseCounter.elements(in: data, upTo: maxElements) >= maxElements {
            guard let size = declared, isDrawable(size) else { return nil }
            return SVGDocument(url: url, key: key, data: data, size: size, engine: .webKit, firstRep: nil, isTooLarge: true)
        }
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

    /// AppKit needs about a kilobyte for each element, copies included.
    private static let maxElements = 1_000_000

    private static func isDrawable(_ size: NSSize) -> Bool {
        size.width.isFinite && size.height.isFinite && size.width > 0 && size.height > 0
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
            if idleReps.count < (data.count > 1_000_000 ? 4 : 8) { idleReps.append(rep) }
            lock.unlock()
        }
        return body(rep)
    }

    private func makeRepresentation() -> NSImageRep? {
        (data.isEmpty ? NSImage(contentsOf: url) : NSImage(data: data))?.representations.first
    }

    /// AppKit cannot be interrupted, and some files keep it busy for minutes: while a drawing has
    /// been running this long, no other one of the same file starts.
    private static let longestDrawing: TimeInterval = 10

    /// Announces a drawing; nil if the file has to be left alone.
    func beginDrawing() -> Int? {
        guard !isTooLargeForAppKit else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let oldest = drawings.values.min(), -oldest.timeIntervalSinceNow > Self.longestDrawing { return nil }
        drawingSerial += 1
        drawings[drawingSerial] = Date()
        return drawingSerial
    }

    func endDrawing(_ ticket: Int) {
        lock.lock(); drawings[ticket] = nil; lock.unlock()
    }

    // MARK: Size

    /// The size of a file in points without parsing it whole: the root tag is enough for nearly
    /// every SVG, and `NSImage` answers for the others.
    static func size(of url: URL) -> NSSize? {
        if let document = cached(url) { return document.size }
        if url.pathExtension.lowercased() == "svg", let file = try? FileHandle(forReadingFrom: url) {
            defer { try? file.close() }
            if let head = try? file.read(upToCount: SVGHeader.length), let size = SVGHeader.size(head), isDrawable(size) {
                return size
            }
        }
        guard let size = NSImage(contentsOf: url)?.size, isDrawable(size) else { return nil }
        return size
    }
}

/// Counts the elements of a file with every copy made by `<use>` written out.
private final class SVGUseCounter: NSObject, XMLParserDelegate {
    /// What an element with an `id` holds: its own elements, and the ones it copies.
    private struct Part {
        var elements = 0
        var copies: [String] = []
    }

    private static let root = ""
    private var parts = [root: Part()]
    /// Whether each open element started a part.
    private var open: [Bool] = []
    private var names = [root]

    /// The count, or `limit` if it is not lower. Zero, without reading the file, if nothing is copied.
    static func elements(in data: Data, upTo limit: Int) -> Int {
        guard ["<use", ":use"].contains(where: { data.range(of: Data($0.utf8)) != nil }) else { return 0 }
        let counter = SVGUseCounter()
        let parser = XMLParser(data: data)
        parser.delegate = counter
        parser.parse()
        var totals: [String: Int] = [:]
        // A part that copies itself is an error, and is not drawn
        var pending: Set<String> = []
        func total(_ name: String) -> Int {
            if let known = totals[name] { return known }
            guard let part = counter.parts[name], pending.insert(name).inserted else { return 0 }
            var sum = part.elements
            for copy in part.copies where sum < limit { sum += total(copy) }
            pending.remove(name)
            totals[name] = min(sum, limit)
            return min(sum, limit)
        }
        return total(root)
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
