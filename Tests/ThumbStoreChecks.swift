//
//  ThumbStoreChecks.swift
//  The checks of Tests/run_thumb_store_checks.py: a thumbnail comes back from the disk as it was, only for the
//  file it was made from, and what is on the disk stays within its two limits.
//

import AppKit
import ImageIO

let tree = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let manager = FileManager.default
var failures = 0

func check(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
    print(condition ? "ok     \(name)" : "FAILED \(name)  \(detail())")
    if !condition { failures += 1 }
}

/// A place for a store, and the store in it with a clock that the checks move.
final class Bench {
    let root: URL
    var limits = ThumbStore.Limits()
    var date = Date()
    private(set) var store: ThumbStore!

    init(_ name: String, leastFree: Int64 = 0) {
        root = tree.appendingPathComponent("stores/\(name)/Thumbnails", isDirectory: true)
        try! manager.createDirectory(at: root.deletingLastPathComponent(), withIntermediateDirectories: true)
        store = ThumbStore(root: root, leastFree: leastFree, now: { [unowned self] in self.date }, limits: { [unowned self] in self.limits })
    }

    /// The same store at the next launch.
    func relaunch() {
        store.settle()
        store = ThumbStore(root: root, leastFree: 0, now: { [unowned self] in self.date }, limits: { [unowned self] in self.limits })
    }

    var folders: [URL] { (try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] }
    var files: [URL] { folders.flatMap { (try? manager.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] } }
    var bytes: Int { files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0) } }
    func tidy() {
        store.settle()
        store.tidy()
        store.settle()
    }
}

func original(_ path: String, in base: URL = tree) -> URL {
    let url = base.appendingPathComponent(path)
    try! manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! Data(path.utf8).write(to: url)
    return url
}

/// Stripes of colors, with noise when it has to weigh.
func picture(_ width: Int, _ height: Int, space: CFString = CGColorSpace.displayP3, hole: Bool = false, alpha: Bool = false, noise: Bool = false) -> NSImage {
    let layout = (hole || alpha ? CGImageAlphaInfo.premultipliedFirst : .noneSkipFirst).rawValue
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: space)!, bitmapInfo: layout)!
    for (index, color) in [(0.9, 0.1, 0.1), (0.1, 0.8, 0.2), (0.1, 0.2, 0.9), (0.5, 0.5, 0.5)].enumerated() {
        context.setFillColor(CGColor(colorSpace: context.colorSpace!, components: [color.0, color.1, color.2, 1])!)
        context.fill(CGRect(x: index * width / 4, y: 0, width: width / 4 + 1, height: height))
    }
    if noise {
        for _ in 0..<(width * height / 12) {
            context.setFillColor(CGColor(colorSpace: context.colorSpace!, components: [.random(in: 0...1), .random(in: 0...1), .random(in: 0...1), 1])!)
            context.fill(CGRect(x: .random(in: 0..<width), y: .random(in: 0..<height), width: 3, height: 3))
        }
    }
    if hole { context.clear(CGRect(x: 0, y: 0, width: width, height: height / 2)) }
    return NSImage(cgImage: context.makeImage()!, size: NSSize(width: width, height: height))
}

func pixels(_ image: NSImage?) -> (width: Int, height: Int, bytes: [UInt8]) {
    guard let image = image?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return (0, 0, []) }
    var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let context = CGContext(data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                            space: CGColorSpace(name: CGColorSpace.displayP3)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return (image.width, image.height, bytes)
}

/// The mean distance between two pictures of the same size, from 0 to 255.
func distance(_ a: NSImage?, _ b: NSImage?) -> Double {
    let first = pixels(a), second = pixels(b)
    guard first.bytes.count == second.bytes.count, !first.bytes.isEmpty else { return 255 }
    return zip(first.bytes, second.bytes).reduce(0.0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(first.bytes.count)
}

// MARK: A thumbnail comes back

do {
    let bench = Bench("back"), file = original("Foto/uno.jpg"), image = picture(512, 342)
    check(bench.store.thumb(of: file, kind: .normal) == nil, "nothing before it is made")
    bench.store.keep(image, of: file, kind: .normal)
    bench.relaunch()
    let back = bench.store.thumb(of: file, kind: .normal)
    check(back?.size == image.size && distance(back, image) < 2, "it is there at the next launch, as it was", "\(back?.size ?? .zero) \(distance(back, image))")
    check(bench.store.thumb(of: file, kind: .embedded) == nil && bench.store.thumb(of: file, kind: .large, size: image.size) == nil, "and not for another kind")
    check((back?.cgImage(forProposedRect: nil, context: nil, hints: nil)?.colorSpace?.name as String?) == CGColorSpace.displayP3 as String, "with its color space")
    let modes = (bench.folders + [bench.root]).compactMap { (try? manager.attributesOfItem(atPath: $0.path))?[.posixPermissions] as? Int }
    check(modes == [0o700, 0o700], "only the person can read the folders", "\(modes)")
    let names = bench.folders + bench.files
    check(!names.contains { $0.path.contains("uno") || $0.path.contains("Foto") } && !bench.files.contains { (try! Data(contentsOf: $0)).range(of: Data("uno".utf8)) != nil }, "no name is written")

    // The file changes
    try! Data("other contents".utf8).write(to: file)
    check(bench.store.thumb(of: file, kind: .normal) == nil, "not for a file that has changed")
    let second = picture(300, 300)
    bench.store.keep(second, of: file, kind: .normal)
    bench.store.settle()
    check(bench.store.thumb(of: file, kind: .normal)?.size == second.size && bench.files.count == 1, "the new one takes its place")
    let date = (try! manager.attributesOfItem(atPath: file.path))[.modificationDate] as! Date
    try! manager.setAttributes([.modificationDate: date.addingTimeInterval(2)], ofItemAtPath: file.path)
    check(bench.store.thumb(of: file, kind: .normal) == nil, "nor for one with another date")

    // A file broken on the disk
    bench.store.keep(second, of: file, kind: .normal)
    bench.store.settle()
    for cut in [0, 20, 48, 300] {
        let place = bench.files[0], data = try! Data(contentsOf: place)
        try! data.prefix(cut).write(to: place)
        if cut < 300 { check(bench.store.thumb(of: file, kind: .normal) == nil, "a file cut at \(cut) bytes is as none") } else { _ = bench.store.thumb(of: file, kind: .normal) }
        try! data.write(to: place)
    }
}

// MARK: What kind of picture

do {
    let bench = Bench("kinds")
    let clear = original("Foto/clear.png"), full = original("Foto/full.png"), video = original("Foto/video.mov")
    let withHole = picture(400, 300, hole: true), withoutHole = picture(400, 300, alpha: true), frame = picture(3840, 2160)
    bench.store.keep(withHole, of: clear, kind: .normal)
    bench.store.keep(withoutHole, of: full, kind: .normal)
    bench.store.keep(frame, of: video, kind: .normal)
    bench.relaunch()
    let back = bench.store.thumb(of: clear, kind: .normal), corner = pixels(back).bytes.suffix(4)
    check(distance(back, withHole) < 2 && corner.last == 0, "what is transparent stays transparent", "\(distance(back, withHole)) \(Array(corner))")
    let opaque = bench.store.thumb(of: full, kind: .normal)
    check(distance(opaque, withoutHole) < 2 && opaque?.cgImage(forProposedRect: nil, context: nil, hints: nil)?.alphaInfo != .premultipliedLast, "a channel with nothing transparent goes")
    let small = bench.store.thumb(of: video, kind: .normal)
    check(small?.size == frame.size && pixels(small).width == 1024, "the frame of a video is smaller, and says its size", "\(small?.size ?? .zero), \(pixels(small).width) pixels")

    // What moves, and what is brighter than white
    let moving = original("Foto/moving.webp"), bright = original("Foto/bright.heic")
    let data = NSMutableData(), writer = CGImageDestinationCreateWithData(data, "com.compuserve.gif" as CFString, 3, nil)!
    for side in 0..<3 { CGImageDestinationAddImage(writer, pixelsImage(side), nil) }
    CGImageDestinationFinalize(writer)
    bench.store.keep(NSImage(data: data as Data)!, of: moving, kind: .normal)
    bench.store.keep(picture(200, 100, space: CGColorSpace.itur_2100_PQ), of: bright, kind: .normal)
    bench.store.settle()
    check(bench.store.thumb(of: moving, kind: .normal) == nil, "an animation is not kept")
    check(bench.store.thumb(of: bright, kind: .normal) == nil, "nor is HDR")
}

func pixelsImage(_ side: Int) -> CGImage { picture(40 + side * 0, 40, noise: side > 0).cgImage(forProposedRect: nil, context: nil, hints: nil)! }

// MARK: As large as needed

do {
    let bench = Bench("large"), file = original("Foto/large.jpg")
    let image = picture(1200, 800)
    bench.store.keep(NSImage(cgImage: image.cgImage(forProposedRect: nil, context: nil, hints: nil)!, size: NSSize(width: 600, height: 400)), of: file, kind: .large)
    bench.relaunch()
    let same = bench.store.thumb(of: file, kind: .large, size: NSSize(width: 600, height: 400))
    check(same?.size == NSSize(width: 600, height: 400) && pixels(same).width == 1200, "the large one, whole")
    let less = bench.store.thumb(of: file, kind: .large, size: NSSize(width: 300, height: 200))
    check(less?.size == NSSize(width: 300, height: 200) && pixels(less).width == 600, "a smaller one is made from it", "\(pixels(less).width)")
    check(bench.store.thumb(of: file, kind: .large, size: NSSize(width: 900, height: 600)) == nil, "a larger one is to be made")
}

// MARK: The limits

do {
    let bench = Bench("days"), day = 86_400.0, start = bench.date
    let old = original("Vecchia/a.jpg"), new = original("Nuova/a.jpg")
    bench.store.keep(picture(100, 100), of: old, kind: .normal)
    bench.store.keep(picture(100, 100), of: new, kind: .normal)
    bench.relaunch()
    bench.date = start.addingTimeInterval(5 * day)
    _ = bench.store.thumb(of: new, kind: .normal)
    bench.tidy()
    check(bench.folders.count == 2, "within the days both stay")
    bench.relaunch()
    bench.date = start.addingTimeInterval(8 * day)
    bench.tidy()
    check(bench.store.thumb(of: old, kind: .normal) == nil && bench.store.thumb(of: new, kind: .normal) != nil && bench.folders.count == 1, "after eight days the one not opened goes, the one seen three days ago stays")
    bench.limits.days = 2
    bench.relaunch()
    bench.date = start.addingTimeInterval(20 * day)
    bench.tidy()
    check(bench.folders.isEmpty, "with fewer days that one goes too")
}

do {
    let bench = Bench("size"), start = bench.date
    // Four folders of ten, each opened a minute after the other
    func file(_ folder: Int, _ index: Int) -> URL { original("Peso\(folder)/\(index).jpg") }
    let files = (0..<4).map { folder in (0..<10).map { file(folder, $0) } }
    let heavy = picture(512, 512, noise: true)
    for folder in 0..<4 {
        bench.date = start.addingTimeInterval(Double(folder) * 60)
        for index in 0..<10 {
            bench.store.keep(heavy, of: files[folder][index], kind: .normal)
            bench.store.settle()
        }
    }
    let whole = bench.bytes
    bench.limits.size = whole
    bench.relaunch()
    bench.tidy()
    check(bench.files.count == 40, "at its size all stays", "\(bench.files.count)")
    // The first folder is opened again: now the second is the one not seen for the longest time
    bench.date = start.addingTimeInterval(1000)
    _ = bench.store.thumb(of: files[0][0], kind: .normal)
    bench.store.settle()
    bench.limits.size = whole * 70 / 100
    bench.tidy()
    func there(_ folder: Int) -> Int { files[folder].filter { bench.store.thumb(of: $0, kind: .normal) != nil }.count }
    let left = (0..<4).map(there)
    check(left[1] == 0 && left[0] == 10 && left[3] == 10 && left[2] > 0 && left[2] < 10, "over its size the folder not opened for the longest time goes first, then a part of the next", "\(left)")
    check(bench.bytes <= bench.limits.size * 9 / 10 && bench.bytes > bench.limits.size * 7 / 10, "a tenth of the room is made, not more", "\(bench.bytes) of \(bench.limits.size)")

    // Written over the limit: it is put in order by itself
    bench.date = start.addingTimeInterval(2000)
    for index in 0..<30 { bench.store.keep(heavy, of: original("Peso9/\(index).jpg"), kind: .normal) }
    bench.store.settle()
    Thread.sleep(forTimeInterval: 0.3)
    bench.store.settle()
    check(bench.bytes <= bench.limits.size, "what is written later brings it back within its size", "\(bench.bytes) of \(bench.limits.size)")
    var counted = -1
    bench.store.measure { counted = $0 }
    let limit = Date().addingTimeInterval(3)
    while counted < 0, Date() < limit { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    check(counted == bench.bytes, "it says how much it takes", "\(counted) and \(bench.bytes)")
}

// MARK: Files that go

do {
    let bench = Bench("gone"), here = original("Cartella/here.jpg"), gone = original("Cartella/gone.jpg")
    for file in [here, gone] { bench.store.keep(picture(100, 100), of: file, kind: .normal) }
    bench.relaunch()
    try! manager.removeItem(at: gone)
    _ = bench.store.thumb(of: here, kind: .normal)
    bench.store.settle()
    check(bench.files.count == 1 && bench.store.thumb(of: here, kind: .normal) != nil, "opening the folder drops the thumbnail of a deleted file")
    bench.store.empty(folder: here.deletingLastPathComponent())
    check(bench.store.thumb(of: here, kind: .normal) == nil, "a folder to be made again has none at once")
    bench.store.settle()
    bench.store.keep(picture(100, 100), of: here, kind: .normal)
    bench.store.settle()
    check(bench.store.thumb(of: here, kind: .normal) != nil, "and then has them again")
    bench.store.empty()
    bench.store.settle()
    check(!manager.fileExists(atPath: bench.root.path) && (try! manager.contentsOfDirectory(atPath: bench.root.deletingLastPathComponent().path)).isEmpty, "thrown away, nothing is left")
    bench.store.keep(picture(100, 100), of: here, kind: .normal)
    bench.store.settle()
    bench.limits.isOn = false
    check(bench.store.thumb(of: here, kind: .normal) == nil, "switched off it gives nothing")
    bench.tidy()
    bench.store.keep(picture(100, 100), of: here, kind: .normal)
    bench.store.settle()
    check(!manager.fileExists(atPath: bench.root.path), "and keeps nothing")
}

do {
    let bench = Bench("full", leastFree: .max), file = original("Pieno/a.jpg")
    bench.tidy()
    bench.store.keep(picture(100, 100), of: file, kind: .normal)
    bench.store.settle()
    check(bench.files.isEmpty, "with little room on the disk it writes nothing")
}

// MARK: A disk image

if CommandLine.arguments.count > 2 {
    let bench = Bench("image"), file = original("Foto/privata.jpg", in: URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true))
    bench.store.keep(picture(100, 100), of: file, kind: .normal)
    bench.store.settle()
    check(bench.files.isEmpty && FileStamp(file) != nil, "what is on a disk image leaves nothing")
}

// MARK: Many at once

do {
    let bench = Bench("many")
    let files = (0..<300).map { original("Molte\($0 % 5)/\($0).jpg") }, image = picture(512, 342, noise: true)
    DispatchQueue.concurrentPerform(iterations: files.count) { bench.store.keep(image, of: files[$0], kind: .normal) }
    let start = Date()
    bench.store.settle()
    let written = Date().timeIntervalSince(start)
    bench.relaunch()
    let count = NSLock()
    var found = 0
    let begin = Date()
    DispatchQueue.concurrentPerform(iterations: files.count) { index in
        if bench.store.thumb(of: files[index], kind: .normal) != nil { count.lock(); found += 1; count.unlock() }
    }
    check(found == 300, "three hundred from many threads", "\(found)")
    print(String(format: "       written in %.2f s, read in %.3f s, %d KB each", written, Date().timeIntervalSince(begin), bench.bytes / 300 / 1000))
}

print(failures == 0 ? "All the checks passed" : "\(failures) checks failed")
exit(failures == 0 ? 0 : 1)
