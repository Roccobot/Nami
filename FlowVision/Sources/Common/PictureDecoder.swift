//
//  PictureDecoder.swift
//  Nami
//

import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// What tells one version of a file from the next: how long it is and when it changed.
struct FileStamp: Hashable {
    let size: Int64
    let seconds: Int64
    let nanoseconds: Int64

    init(size: Int64, seconds: Int64, nanoseconds: Int64) {
        (self.size, self.seconds, self.nanoseconds) = (size, seconds, nanoseconds)
    }

    init?(_ url: URL) {
        var facts = stat()
        guard url.isFileURL, stat(url.path, &facts) == 0 else { return nil }
        self.init(size: Int64(facts.st_size), seconds: Int64(facts.st_mtimespec.tv_sec), nanoseconds: Int64(facts.st_mtimespec.tv_nsec))
    }
}

/// Decodes once the pictures that would otherwise be decoded again for every size of the zoom.
///
/// A PNG, a WebP, a TIFF, a PSD or a RAW takes from a tenth of a second to some seconds, by its pixels, while
/// a smaller copy made from pixels in memory takes less than a tenth. Here the pixels are copied once in
/// memory, whoever needs the same file shares them, and the line goes by need: the picture on show passes
/// before its neighbors. Of a JPEG or a HEIC macOS makes a small copy faster than it reads the whole: they
/// open that way, and their own pixels are read right after, for the zoom.
///
/// An AVIF is a case of its own: ImageIO never keeps what it has decoded, not even for a redraw, and macOS
/// decodes one at a time for the whole computer, so whoever asks first makes the others wait. Its thumbnails
/// are in the same line too, behind everybody.
final class PictureDecoder {

    enum Need: Int, Comparable {
        /// For a small copy only: the pixels are not kept.
        case thumbnail
        /// For a picture next to the one on show.
        case neighbor
        /// For the picture on show.
        case viewer

        static func < (a: Need, b: Need) -> Bool { a.rawValue < b.rawValue }
    }

    static let shared = PictureDecoder()

    private static let formats: Set = ["avif", "png", "webp", "tif", "tiff", "psd", "jp2", "tga"]
    /// The only ones worth it also in HDR, besides those above: what the others need is quick.
    private static let hdrFormats: Set = ["exr", "hdr"]
    /// The only ones worth it also for their own pixels.
    private static let wholeFormats: Set = ["jpg", "jpeg", "jpe", "jfif", "heic", "heif", "hif", "bmp"]

    /// The formats it is for: at any size, or only as large as they are with `isWhole`.
    static func handles(_ url: URL, isHDR: Bool = false, isWhole: Bool = false) -> Bool {
        guard url.isFileURL else { return false }
        let format = url.pathExtension.lowercased()
        return formats.contains(format) || isRaw(format) || isHDR && hdrFormats.contains(format) || isWhole && wholeFormats.contains(format)
    }

    /// Those that open without their own pixels, and zoom better with them.
    static func opensSmall(_ url: URL) -> Bool { url.isFileURL && wholeFormats.contains(url.pathExtension.lowercased()) }

    /// Whether even its thumbnail takes the time of the whole picture. A RAW has a small image inside.
    static func isSlowThumbnail(_ url: URL) -> Bool {
        handles(url) && !isRaw(url.pathExtension.lowercased())
    }

    private static func isRaw(_ format: String) -> Bool {
        UTType(filenameExtension: format)?.conforms(to: .rawImage) ?? false
    }

    /// Those that macOS reads one at a time.
    static func isAlone(format: String) -> Bool { format.lowercased() == "avif" }

    /// How many bytes of pixels can stay in memory, besides the picture on show.
    private let budget: Int
    /// What reads a file: the checks put one of their own.
    private let read: (URL, Bool) -> CGImage?

    init(budget: Int = min(1 << 30, Int(clamping: ProcessInfo.processInfo.physicalMemory / 16)),
         read: @escaping (URL, Bool) -> CGImage? = { $1 ? PictureDecoder.decodedHDR($0) : PictureDecoder.decoded($0) }) {
        self.budget = budget
        self.read = read
        let pressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .global(qos: .utility))
        pressure.setEventHandler { [weak self] in self?.forget() }
        pressure.resume()
        self.pressure = pressure
    }

    private var pressure: DispatchSourceMemoryPressure?

    // MARK: The line

    /// The file as it is on disk: one that has changed is another picture.
    private struct Key: Hashable {
        let path: String
        let stamp: FileStamp
        /// With the brightness of HDR, or without.
        let isHDR: Bool

        init?(_ url: URL, isHDR: Bool) {
            guard let stamp = FileStamp(url) else { return nil }
            path = url.path
            self.stamp = stamp
            self.isHDR = isHDR
        }
    }

    private final class Ticket {
        let key: Key
        let isAlone: Bool
        var need: Need
        var number: Int
        /// The answer, once there is one: a picture that cannot be read has none inside.
        var answer: CGImage??
        /// It left the line before its turn.
        var isDropped = false
        /// Somebody is waiting for the picture itself, and not only making it ready.
        var isWanted = false

        init(key: Key, isAlone: Bool, need: Need, number: Int) {
            self.key = key
            self.isAlone = isAlone
            self.need = need
            self.number = number
        }
    }

    private struct Kept {
        let image: CGImage
        var need: Need
        var used: Int
        var bytes: Int { image.bytesPerRow * image.height }
    }

    private let state = NSCondition()
    private var line: [Ticket] = []
    private var running: [Ticket] = []
    private var kept: [Key: Kept] = [:]
    /// The files that have to be read in another way: nobody waits twice to know it.
    private var declined: Set<Key> = []
    private var count = 0
    /// How many times somebody has asked for a picture to show, or to make ready.
    private var visits = 0
    /// How many files it has read: for the checks.
    private var reads = 0
    var filesRead: Int {
        state.lock()
        defer { state.unlock() }
        return reads
    }

    /// The picture in the file, upright and with its pixels in memory. Waits for its turn: never to be called
    /// on the main thread if it can be avoided. None when the file has to be read in another way.
    func picture(at url: URL, for need: Need, isHDR: Bool = false, isWhole: Bool = false) -> CGImage? {
        ask(url, for: need, isHDR: isHDR, isWhole: isWhole, isWanted: true).image
    }

    /// Makes ready the picture of a file that may be opened soon. Says if it is still worth preparing what
    /// is made from it: not when the picture on show has changed in the meantime.
    @discardableResult
    func prepare(_ url: URL, for need: Need, isHDR: Bool = false, isWhole: Bool = false) -> Bool {
        !ask(url, for: need, isHDR: isHDR, isWhole: isWhole, isWanted: false).isDropped
    }

    /// The pixels that are already in memory, without waiting for any.
    func ready(at url: URL, isHDR: Bool = false) -> CGImage? {
        guard let key = Key(url, isHDR: isHDR) else { return nil }
        state.lock()
        defer { state.unlock() }
        return kept[key]?.image
    }

    private func ask(_ url: URL, for need: Need, isHDR: Bool, isWhole: Bool, isWanted: Bool) -> (image: CGImage?, isDropped: Bool) {
        let isAlone = Self.isAlone(format: url.pathExtension)
        // The thumbnails of the others are made faster by ImageIO, all together
        guard Self.handles(url, isHDR: isHDR, isWhole: isWhole), need > .thumbnail || isAlone, let key = Key(url, isHDR: isHDR) else { return (nil, false) }
        state.lock()
        defer { state.unlock() }
        if need > .thumbnail { visits += 1 }
        if let image = used(key, for: need) { return (image, false) }
        if declined.contains(key) { return (nil, false) }

        // Whoever asks for a file that is already in line joins it, and can move it up
        count += 1
        let ticket: Ticket
        if let other = (running + line).first(where: { $0.key == key }) {
            ticket = other
            if need > ticket.need { (ticket.need, ticket.number) = (need, count) }
        } else {
            ticket = Ticket(key: key, isAlone: isAlone, need: need, number: count)
            line.append(ticket)
        }
        if isWanted { ticket.isWanted = true }
        state.broadcast()
        while ticket.answer == nil {
            if isTurn(of: ticket) {
                decode(ticket, at: url)
            } else {
                state.wait()
            }
        }
        return (ticket.answer ?? nil, ticket.isDropped)
    }

    /// The picture on show is about to change: it and its neighbors leave the line, and those that somebody is
    /// waiting for go behind everybody.
    func dropNeighbors() {
        state.lock()
        defer { state.unlock() }
        for ticket in line where ticket.need > .thumbnail {
            if ticket.isWanted {
                ticket.need = .thumbnail
            } else {
                ticket.answer = .some(nil)
                ticket.isDropped = true
            }
        }
        line.removeAll { $0.isDropped }
        state.broadcast()
    }

    /// The viewer has closed: the memory is free after a while, in case it opens again.
    func rest(for seconds: Double = 30) {
        dropNeighbors()
        forget(after: seconds)
    }

    /// Frees the memory after a while, unless somebody asks for a picture in the meantime.
    func forget(after seconds: Double) {
        state.lock()
        let mark = visits
        state.unlock()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            state.lock()
            if visits == mark { kept = [:] }
            state.unlock()
        }
    }

    /// Frees the memory.
    func forget() {
        state.lock()
        kept = [:]
        state.unlock()
    }

    /// The first of the line: the strongest need, and with the same one the last who came for the viewer,
    /// that has the picture on show now, and the first for the others.
    private func next(isAlone: Bool) -> Ticket? {
        line.filter { $0.isAlone == isAlone }.max { a, b in
            if a.need != b.need { return a.need < b.need }
            return a.need == .viewer ? a.number < b.number : a.number > b.number
        }
    }

    /// Three files are read together, each with a core of its own and without filling the memory, and the
    /// picture on show never waits for three neighbors.
    private func isTurn(of ticket: Ticket) -> Bool {
        guard next(isAlone: ticket.isAlone) === ticket else { return false }
        let busy = running.filter { $0.isAlone == ticket.isAlone }.count
        return busy < (ticket.isAlone ? 1 : ticket.need == .viewer ? 4 : 3)
    }

    /// Called and left with the lock held, that is open while the file is read.
    private func decode(_ ticket: Ticket, at url: URL) {
        line.removeAll { $0 === ticket }
        running.append(ticket)
        // There may be room for the next one too
        state.broadcast()
        state.unlock()
        let image = autoreleasepool { read(url, ticket.key.isHDR) }
        state.lock()
        running.removeAll { $0 === ticket }
        reads += 1
        ticket.answer = .some(image)
        if let image {
            if ticket.need > .thumbnail { keep(image, at: ticket.key, for: ticket.need) }
        } else {
            declined.insert(ticket.key)
        }
        state.broadcast()
    }

    // MARK: The memory

    private func used(_ key: Key, for need: Need) -> CGImage? {
        guard var entry = kept[key] else { return nil }
        if need > .thumbnail {
            count += 1
            entry.used = count
            if need == .viewer { lowerViewers() }
            entry.need = max(entry.need, need)
            kept[key] = entry
        }
        return entry.image
    }

    private func keep(_ image: CGImage, at key: Key, for need: Need) {
        // A file that has changed leaves no old pixels behind
        for old in kept.keys where old.path == key.path && old.stamp != key.stamp { kept[old] = nil }
        if need == .viewer { lowerViewers() }
        count += 1
        kept[key] = Kept(image: image, need: need, used: count)
        // The picture on show always stays
        func others() -> [Key: Kept] { kept.filter { $0.value.need != .viewer } }
        while others().values.reduce(0, { $0 + $1.bytes }) > budget,
              let oldest = others().min(by: { $0.value.used < $1.value.used })?.key {
            kept[oldest] = nil
        }
    }

    /// Only the last picture asked by the viewer counts as the one on show.
    private func lowerViewers() {
        for key in kept.keys where kept[key]?.need == .viewer { kept[key]?.need = .neighbor }
    }

    // MARK: Small copies

    /// A copy whose long side is at most `side`, for a thumbnail.
    static func copy(of image: CGImage, side: Int) -> CGImage? {
        let ratio = min(Double(side) / Double(max(image.width, image.height, 1)), 1)
        let width = max(Int((Double(image.width) * ratio).rounded()), 1), height = max(Int((Double(image.height) * ratio).rounded()), 1)
        let own = image.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil }
        guard let space = own ?? CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let isOpaque = [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let layout = (isOpaque ? CGImageAlphaInfo.noneSkipFirst : .premultipliedFirst).rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: layout)
        context?.interpolationQuality = .high
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context?.makeImage()
    }

    // MARK: Reading

    /// One for every picture, because making it takes as long as turning one.
    private static let painter = CIContext(options: [.cacheIntermediates: false])
    /// A picture that takes more than this is left to who reads it a piece at a time.
    private static let largest = Int(clamping: ProcessInfo.processInfo.physicalMemory / 8)

    /// The pixels of the file in memory, upright. None for what this is not made for: several pictures in
    /// a file, and the brightness of PQ and HLG, which Core Image has to read from the file.
    static func decoded(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) == 1,
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary),
              let space = image.colorSpace, !CGColorSpaceUsesITUR_2100TF(space), image.bytesPerRow * image.height <= largest else { return nil }
        let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let turn = (facts?[kCGImagePropertyOrientation] as? UInt32).flatMap(CGImagePropertyOrientation.init) ?? .up
        // Core Image turns only colors that it can also write
        guard turn == .up || space.model == .rgb else { return nil }
        guard let pixels = image.dataProvider?.data, CFDataGetLength(pixels) >= image.bytesPerRow * (image.height - 1),
              let provider = CGDataProvider(data: pixels),
              let copy = CGImage(width: image.width, height: image.height, bitsPerComponent: image.bitsPerComponent,
                                 bitsPerPixel: image.bitsPerPixel, bytesPerRow: image.bytesPerRow, space: space,
                                 bitmapInfo: image.bitmapInfo, provider: provider, decode: image.decode,
                                 shouldInterpolate: image.shouldInterpolate, intent: image.renderingIntent) else { return nil }
        guard turn != .up else { return copy }
        let turned = CIImage(cgImage: copy).oriented(turn)
        let upright = painter.createCGImage(turned, from: turned.extent, format: copy.bitsPerComponent > 8 ? .RGBA16 : .RGBA8, colorSpace: space, deferred: false)
        guard [.none, .noneSkipFirst, .noneSkipLast].contains(copy.alphaInfo), let upright, let pixels = upright.dataProvider else { return upright }
        // Core Image always adds a channel for the transparency: an opaque picture stays one
        let layout = upright.bitmapInfo.rawValue & ~CGBitmapInfo.alphaInfoMask.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue
        return CGImage(width: upright.width, height: upright.height, bitsPerComponent: upright.bitsPerComponent, bitsPerPixel: upright.bitsPerPixel,
                       bytesPerRow: upright.bytesPerRow, space: space, bitmapInfo: CGBitmapInfo(rawValue: layout), provider: pixels, decode: nil,
                       shouldInterpolate: true, intent: upright.renderingIntent)
    }

    /// The same with the brightness of HDR, as `getResizedImageUsingCI` makes it.
    static func decodedHDR(_ url: URL) -> CGImage? {
        guard #available(macOS 14.0, *), let space = CGColorSpace(name: CGColorSpace.itur_2100_PQ),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) == 1,
              let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true, .expandToHDR: true]),
              image.extent.width * image.extent.height * 4 <= Double(largest) else { return nil }
        return painter.createCGImage(image, from: image.extent, format: .RGB10, colorSpace: space, deferred: false)
    }
}
