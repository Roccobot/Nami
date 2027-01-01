//
//  ThumbStore.swift
//  Nami
//

import AppKit
import CryptoKit
import DiskArbitration
import ImageIO
import UniformTypeIdentifiers

/// Keeps the thumbnails on the disk, so a folder seen before is there at once at the next launch.
///
/// They are files in the caches of the person, one folder for each folder of pictures: no name of a picture is
/// written anywhere. Two limits hold: a folder not opened for some days goes, and when the whole store reaches
/// its size the folders not opened for the longest time go first, only as many as needed. The date of a folder
/// of the store is the last time its pictures were seen. A thumbnail says which file it is of, by size and date
/// of change: one of a file that has changed is never shown.
final class ThumbStore {

    struct Limits: Equatable {
        var isOn = true
        /// In bytes.
        var size = 1_000_000_000
        var days = 7
    }

    /// Thumbnails of one file made in different ways, each with a file of its own.
    enum Kind: String {
        case normal = "n"
        /// From the small image that a photo has inside.
        case embedded = "e"
        /// As large as the grid needs it: one alone, the largest asked so far, and the others are made from it.
        case large = "l"
    }

    private let root: URL
    private let limits: () -> Limits
    private let now: () -> Date
    /// How much of the disk must be left free for it to write.
    private let leastFree: Int64

    init(root: URL, leastFree: Int64 = 5_000_000_000, now: @escaping () -> Date = { Date() }, limits: @escaping () -> Limits) {
        self.root = root
        self.leastFree = leastFree
        self.now = now
        self.limits = limits
    }

    // MARK: Reading

    /// The thumbnail of a file, decoded. None if there is none, if the file has changed since, or if it is smaller
    /// than `size`, in points.
    func thumb(of url: URL, kind: Kind, size: NSSize? = nil) -> NSImage? {
        guard limits().isOn, let stamp = FileStamp(url) else { return nil }
        let folder = Self.folder(of: url)
        guard let data = try? Data(contentsOf: place(of: url, in: folder, kind: kind)),
              let header = Header(data), header.stamp == stamp,
              let source = CGImageSourceCreateWithData(data.dropFirst(Header.length) as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
        // Plain pixels: macOS draws an image that comes from a JPEG roughly when it is much smaller on screen
        guard let size, kind == .large else {
            touch(folder)
            return NSImage(cgImage: PictureDecoder.copy(of: image, side: max(image.width, image.height)) ?? image, size: header.size)
        }
        let side = Int((max(size.width, size.height) * 2).rounded())
        guard max(image.width, image.height) >= side - 1 else { return nil }
        touch(folder)
        let isClose = max(image.width, image.height) <= side + 1
        return NSImage(cgImage: PictureDecoder.copy(of: image, side: isClose ? max(image.width, image.height) : side) ?? image, size: size)
    }

    // MARK: Writing

    /// Two at a time, behind everything that the person is waiting for.
    private let writers: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .utility
        return queue
    }()
    /// The long side of what is kept, in pixels, except for `.large`: a frame of a video comes whole.
    private static let longestSide = 1024

    /// Writes the thumbnail just made of a file, later and away from who calls. What moves, and the brightness of
    /// HDR, would be lost in it: those are made again each time.
    func keep(_ image: NSImage, of url: URL, kind: Kind) {
        guard limits().isOn, hasRoom, let stamp = FileStamp(url), Self.isStill(image),
              let whole = image.cgImage(forProposedRect: nil, context: nil, hints: nil), !Self.isHDR(whole) else { return }
        let size = image.size
        writers.addOperation { [weak self] in
            autoreleasepool {
                guard let self, self.limits().isOn else { return }
                let folder = Self.folder(of: url)
                guard self.mayKeep(what: folder.path),
                      let picture = kind != .large && max(whole.width, whole.height) > Self.longestSide
                        ? PictureDecoder.copy(of: whole, side: Self.longestSide)
                        : whole.bitsPerComponent > 8 ? PictureDecoder.copy(of: whole, side: max(whole.width, whole.height)) : whole,
                      let body = Self.encoded(picture) else { return }
                var data = Header(stamp: stamp, size: size).data
                data.append(body)
                let place = self.place(of: url, in: folder, kind: kind)
                do {
                    try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                            attributes: [.posixPermissions: 0o700])
                    try data.write(to: place, options: .atomic)
                } catch { return }
                self.touch(folder)
                self.hasWritten(data.count)
            }
        }
    }

    /// Waits for what is still to be written: for the checks.
    func settle() {
        writers.waitUntilAllOperationsAreFinished()
        keeper.sync {}
    }

    private static func isHDR(_ image: CGImage) -> Bool {
        image.colorSpace.map { CGColorSpaceUsesITUR_2100TF($0) || CGColorSpaceUsesExtendedRange($0) } ?? false
    }

    private static func isStill(_ image: NSImage) -> Bool {
        guard image.representations.count == 1 else { return false }
        let frames = (image.representations.first as? NSBitmapImageRep)?.value(forProperty: .frameCount) as? Int
        return frames ?? 1 <= 1
    }

    // MARK: The format

    /// JPEG for what is opaque: written and read in about a millisecond, for some 65 kB. HEIC takes half the room and
    /// thirty times as long to write, pixels compressed without loss take six times the room. PNG for what is transparent.
    static func encoded(_ image: CGImage) -> Data? {
        let isOpaque = !hasTransparency(image)
        let type = isOpaque ? UTType.jpeg : .png
        // An opaque picture with a channel for the transparency is written without it
        let picture = isOpaque && ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) ? solid(image) ?? image : image
        let data = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(writer, picture, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(writer) ? data as Data : nil
    }

    private static func hasTransparency(_ image: CGImage) -> Bool {
        guard ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) else { return false }
        let width = image.width, height = image.height
        var alpha = [UInt8](repeating: 0, count: width * height)
        return alpha.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return true }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return bytes.contains { $0 < 255 }
        }
    }

    private static func solid(_ image: CGImage) -> CGImage? {
        guard let space = image.colorSpace, space.model == .rgb,
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }

    /// What comes before the image: which file it is of, and the size in points it is shown with.
    private struct Header {
        static let mark = Array("NamiTh01".utf8)
        static let length = 48

        let stamp: FileStamp
        let size: NSSize

        init(stamp: FileStamp, size: NSSize) {
            self.stamp = stamp
            self.size = size
        }

        init?(_ data: Data) {
            guard data.count > Self.length, data.prefix(8).elementsEqual(Self.mark) else { return nil }
            let words = data.withUnsafeBytes { bytes in (1..<6).map { UInt64(littleEndian: bytes.loadUnaligned(fromByteOffset: $0 * 8, as: UInt64.self)) } }
            stamp = FileStamp(size: Int64(bitPattern: words[0]), seconds: Int64(bitPattern: words[1]), nanoseconds: Int64(bitPattern: words[2]))
            size = NSSize(width: Double(bitPattern: words[3]), height: Double(bitPattern: words[4]))
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return nil }
        }

        var data: Data {
            var data = Data(Self.mark)
            for word in [UInt64(bitPattern: stamp.size), UInt64(bitPattern: stamp.seconds), UInt64(bitPattern: stamp.nanoseconds),
                         Double(size.width).bitPattern, Double(size.height).bitPattern] {
                withUnsafeBytes(of: word.littleEndian) { data.append(contentsOf: $0) }
            }
            return data
        }
    }

    // MARK: Places

    private static func folder(of url: URL) -> URL { url.deletingLastPathComponent() }

    private static func code(_ text: String) -> String {
        SHA256.hash(data: Data(text.precomposedStringWithCanonicalMapping.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    private func home(of folder: URL) -> URL { root.appendingPathComponent(Self.code(folder.path), isDirectory: true) }

    private func place(of url: URL, in folder: URL, kind: Kind) -> URL {
        home(of: folder).appendingPathComponent(Self.code(url.lastPathComponent) + kind.rawValue)
    }

    // MARK: What stays out

    private let volumes = NSLock()
    private var answers: [String: Bool] = [:]

    /// What is on a disk image, or on an encrypted disk when this store is not on one, leaves nothing here: closing
    /// that disk has to be enough to hide it.
    private func mayKeep(what path: String) -> Bool {
        var facts = statfs()
        guard statfs(path, &facts) == 0 else { return false }
        let mount = withUnsafeBytes(of: &facts.f_mntonname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        if mount == "/" || mount.hasPrefix("/System/Volumes/") { return true }
        volumes.lock()
        defer { volumes.unlock() }
        let name = "\(mount) \(facts.f_fsid.val.0) \(facts.f_fsid.val.1)"
        if let answer = answers[name] { return answer }
        let disk = URL(fileURLWithPath: mount, isDirectory: true)
        let isSafe = !Self.isDiskImage(disk) && (!Self.isEncrypted(disk) || Self.isEncrypted(root.deletingLastPathComponent()))
        answers[name] = isSafe
        return isSafe
    }

    private static func isEncrypted(_ place: URL) -> Bool {
        (try? place.resourceValues(forKeys: [.volumeIsEncryptedKey]))?.volumeIsEncrypted ?? false
    }

    private static func isDiskImage(_ volume: URL) -> Bool {
        guard let session = DASessionCreate(nil), let disk = DADiskCreateFromVolumePath(nil, session, volume as CFURL),
              let facts = DADiskCopyDescription(disk) as? [CFString: Any] else { return false }
        return facts[kDADiskDescriptionDeviceProtocolKey] as? String == "Virtual Interface" || facts[kDADiskDescriptionDeviceModelKey] as? String == "Disk Image"
    }

    // MARK: The limits

    /// Does one thing at a time: what is here is put in order by it alone.
    private let keeper = DispatchQueue(label: "com.roccobot.nami.thumbstore", qos: .utility)
    private let state = NSLock()
    /// When each folder was last marked as seen, in this launch.
    private var seen: [String: Date] = [:]
    /// The bytes on the disk, once counted.
    private var total: Int?
    private var lastTidy: Date?
    private var hasRoomLeft = true
    private var isTidying = false
    private var isTidyPlanned = false
    /// The bytes written while it was putting things in order.
    private var late = 0
    private static let seenAgain: TimeInterval = 600, tidyAgain: TimeInterval = 12 * 3600

    private var hasRoom: Bool {
        state.lock()
        defer { state.unlock() }
        return hasRoomLeft
    }

    /// Marks a folder as seen now, and then drops the thumbnails of the files no longer in it.
    private func touch(_ folder: URL) {
        let date = now(), home = home(of: folder)
        state.lock()
        if let last = seen[home.lastPathComponent], date.timeIntervalSince(last) < Self.seenAgain { return state.unlock() }
        seen[home.lastPathComponent] = date
        let isTidyDue = !isTidyPlanned && lastTidy.map { date.timeIntervalSince($0) > Self.tidyAgain } ?? true
        if isTidyDue { isTidyPlanned = true }
        state.unlock()
        keeper.async { [weak self] in
            try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: home.path)
            self?.sweep(home, of: folder)
            try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: home.path)
        }
        // At the first folder of a launch there is something better to do with the disk
        if isTidyDue { keeper.asyncAfter(deadline: .now() + 10) { [weak self] in self?.tidy() } }
    }

    private func sweep(_ home: URL, of folder: URL) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path),
              let kept = try? FileManager.default.contentsOfDirectory(atPath: home.path) else { return }
        let codes = Set(names.map(Self.code))
        for file in kept where file.count == 25 && !codes.contains(String(file.dropLast())) {
            try? FileManager.default.removeItem(at: home.appendingPathComponent(file))
        }
    }

    private func hasWritten(_ bytes: Int) {
        state.lock()
        // A file takes whole blocks of the disk
        let bytes = (bytes + 4095) / 4096 * 4096
        if let sum = total { total = sum + bytes }
        late += bytes
        let isFull = (total ?? 0) > limits().size
        state.unlock()
        if isFull { tidy() }
    }

    /// Counts what there is and brings it within the limits.
    func tidy() {
        state.lock()
        defer { state.unlock() }
        guard !isTidying else { return }
        isTidying = true
        keeper.async { [weak self] in self?.putInOrder() }
    }

    private struct Shelf {
        let place: URL
        let seen: Date
        var files: [(place: URL, bytes: Int, written: Date)]
        var bytes: Int { files.reduce(0) { $0 + $1.bytes } }
    }

    private func shelves() -> [Shelf] {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .totalFileAllocatedSizeKey]
        let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: Array(keys))) ?? []
        return folders.compactMap { folder in
            guard let date = (try? folder.resourceValues(forKeys: keys))?.contentModificationDate,
                  let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys)) else { return nil }
            return Shelf(place: folder, seen: date, files: files.map { file in
                let facts = try? file.resourceValues(forKeys: keys)
                return (file, facts?.totalFileAllocatedSize ?? 0, facts?.contentModificationDate ?? .distantPast)
            })
        }
    }

    private func putInOrder() {
        let limits = limits(), manager = FileManager.default
        state.lock()
        late = 0
        state.unlock()
        if !limits.isOn {
            try? manager.removeItem(at: root)
            return hasOrder(total: 0)
        }
        // What an app closed halfway has thrown away
        let parent = root.deletingLastPathComponent()
        for name in (try? manager.contentsOfDirectory(atPath: parent.path)) ?? [] where name.hasPrefix(root.lastPathComponent + "-") {
            try? manager.removeItem(at: parent.appendingPathComponent(name))
        }
        let oldest = now().addingTimeInterval(-Double(limits.days) * 86_400)
        var left: [Shelf] = []
        for shelf in shelves() {
            if shelf.seen < oldest || shelf.files.isEmpty {
                try? manager.removeItem(at: shelf.place)
            } else {
                left.append(shelf)
            }
        }
        var sum = left.reduce(0) { $0 + $1.bytes }
        if sum > limits.size {
            // A tenth of the room is made at once, so the next pictures find it
            let goal = limits.size / 10 * 9
            for shelf in left.sorted(by: { $0.seen < $1.seen }) where sum > goal {
                if sum - shelf.bytes >= goal {
                    try? manager.removeItem(at: shelf.place)
                    sum -= shelf.bytes
                    continue
                }
                for file in shelf.files.sorted(by: { $0.written < $1.written }) where sum > goal {
                    try? manager.removeItem(at: file.place)
                    sum -= file.bytes
                }
                // What goes from a folder is no visit to it
                try? manager.setAttributes([.modificationDate: shelf.seen], ofItemAtPath: shelf.place.path)
            }
        }
        hasOrder(total: sum)
    }

    private func hasOrder(total sum: Int) {
        var free = Int64.max
        let place = root.deletingLastPathComponent()
        if let room = (try? place.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage, room > 0 { free = room }
        state.lock()
        // What came in the meantime may have been counted already: better too much than too little
        total = sum + late
        lastTidy = now()
        hasRoomLeft = free > leastFree
        isTidying = false
        isTidyPlanned = false
        let isFull = late > 0 && sum + late > limits().size
        state.unlock()
        if isFull { tidy() }
    }

    // MARK: By hand

    /// How much of the disk it takes. Answers on the main thread.
    func measure(_ done: @escaping (Int) -> Void) {
        keeper.async { [weak self] in
            let sum = self?.shelves().reduce(0) { $0 + $1.bytes } ?? 0
            DispatchQueue.main.async { done(sum) }
        }
    }

    /// Throws everything away, or what is of one folder, whose thumbnails are then made again. What is thrown
    /// away is out of reach at once, and leaves the disk right after.
    func empty(folder: URL? = nil, _ done: (() -> Void)? = nil) {
        writers.cancelAllOperations()
        let place = folder.map(home(of:)) ?? root
        let gone = root.deletingLastPathComponent().appendingPathComponent(root.lastPathComponent + "-" + UUID().uuidString)
        try? FileManager.default.moveItem(at: place, to: gone)
        state.lock()
        if folder == nil { (total, seen) = (0, [:]) } else { seen[place.lastPathComponent] = nil }
        state.unlock()
        keeper.async {
            try? FileManager.default.removeItem(at: gone)
            if let done { DispatchQueue.main.async(execute: done) }
        }
    }
}
