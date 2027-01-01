//
//  PictureDecoderChecks.swift
//  The checks of Tests/run_picture_decoder_checks.py: a picture is read once for everybody, in the order
//  of who needs it most, and the memory stays within its limit.
//

import CoreGraphics
import Foundation
import ImageIO

let tree = CommandLine.arguments[1]
var failures = 0

func check(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
    print(condition ? "ok     \(name)" : "FAILED \(name)  \(detail())")
    if !condition { failures += 1 }
}

func file(_ name: String, as format: String = "avif") -> URL {
    let url = URL(fileURLWithPath: tree + "/" + name + "." + format)
    if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: Data(name.utf8)) }
    return url
}

func picture(_ width: Int, _ height: Int, alpha: CGImageAlphaInfo = .noneSkipFirst) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.displayP3)!, bitmapInfo: alpha.rawValue)!
    context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height / 2))
    return context.makeImage()!
}

/// A reader that writes down what it reads, and that can be held.
final class Reader {
    private let lock = NSCondition()
    private var names: [String] = []
    private var isHeld = false
    private(set) var most = 0
    private var reading = 0

    var read: [String] { lock.lock(); defer { lock.unlock() }; return names }
    func hold() { lock.lock(); isHeld = true; lock.unlock() }
    func go() { lock.lock(); isHeld = false; lock.broadcast(); lock.unlock() }

    func callAsFunction(_ url: URL) -> CGImage? {
        lock.lock()
        names.append(url.deletingPathExtension().lastPathComponent)
        reading += 1
        most = max(most, reading)
        while isHeld { lock.wait() }
        reading -= 1
        lock.unlock()
        return url.lastPathComponent.hasPrefix("broken") ? nil : picture(100, 50)
    }

    func waitFor(_ count: Int) {
        let limit = Date().addingTimeInterval(5)
        while read.count < count, Date() < limit { usleep(2000) }
    }
}

// Shared by who asks for it together
do {
    let reader = Reader(), decoder = PictureDecoder(budget: 1 << 20, read: { url, _ in reader(url) })
    var answers = [CGImage?](repeating: nil, count: 8)
    let lock = NSLock(), shared = file("a")
    DispatchQueue.concurrentPerform(iterations: 8) { n in
        let image = decoder.picture(at: shared, for: n % 2 == 0 ? .viewer : .thumbnail)
        lock.lock(); answers[n] = image; lock.unlock()
    }
    check(answers.allSatisfy { $0 != nil }, "everybody who asks has the picture")
    _ = decoder.picture(at: file("a"), for: .viewer)
    _ = decoder.picture(at: file("a"), for: .thumbnail)
    check(reader.read.filter { $0 == "a" }.count <= 2, "the file is read once and not for every size", "\(reader.read)")
    check(reader.most == 1, "one file at a time", "\(reader.most)")
    let before = reader.read.count
    _ = decoder.picture(at: file("b"), for: .thumbnail)
    _ = decoder.picture(at: file("b"), for: .thumbnail)
    check(reader.read.count == before + 2, "the pixels read for a thumbnail are not kept")
    check(decoder.picture(at: file("photo", as: "jpg"), for: .viewer) == nil && decoder.picture(at: file("photo", as: "png"), for: .thumbnail) == nil
          && decoder.picture(at: file("photo", as: "gif"), for: .viewer, isWhole: true) == nil && reader.read.count == before + 2,
          "ImageIO makes the small copies of a JPEG, the thumbnails of a PNG and everything of a GIF")
    check(decoder.picture(at: URL(fileURLWithPath: tree + "/missing.avif"), for: .viewer) == nil && reader.read.count == before + 2, "no file, no picture")
    check(decoder.picture(at: file("broken"), for: .viewer) == nil, "a file that cannot be read has no picture")
    check(decoder.picture(at: file("broken"), for: .viewer) == nil && reader.read.filter { $0 == "broken" }.count == 1, "and is not read again to know it")
}

// What each format is read for
do {
    let reader = Reader()
    var bright: [Bool] = []
    let decoder = PictureDecoder(budget: 1 << 20, read: { url, isHDR in bright.append(isHDR); return reader(url) })
    for format in ["png", "webp", "tif", "psd", "jp2", "tga", "arw", "dng", "nef", "cr3"] {
        let before = reader.read.count
        for _ in 0..<3 { _ = decoder.picture(at: file("size", as: format), for: .viewer) }
        check(reader.read.count == before + 1, "\(format): one reading for every size")
    }
    let before = reader.read.count
    for _ in 0..<2 { _ = decoder.picture(at: file("whole", as: "heic"), for: .viewer, isWhole: true) }
    check(reader.read.count == before + 1 && bright.allSatisfy { !$0 }, "a HEIC is read for its own pixels")
    _ = decoder.picture(at: file("size", as: "arw"), for: .viewer, isHDR: true)
    check(reader.read.count == before + 2 && bright.last == true, "the brightness of HDR is another picture")
    check(PictureDecoder.isSlowThumbnail(file("size", as: "png")) && !PictureDecoder.isSlowThumbnail(file("size", as: "arw")) && !PictureDecoder.isSlowThumbnail(file("whole", as: "heic")),
          "a RAW and a HEIC have a small image inside, a PNG does not")
}

// A file that changes is another picture
do {
    let reader = Reader(), decoder = PictureDecoder(budget: 1 << 20, read: { url, _ in reader(url) })
    let url = file("changed")
    _ = decoder.picture(at: url, for: .viewer)
    try! Data("another content".utf8).write(to: url)
    _ = decoder.picture(at: url, for: .viewer)
    _ = decoder.picture(at: url, for: .viewer)
    check(reader.read.count == 2, "a file that has changed is read again", "\(reader.read)")
}

// The order of the line
do {
    let reader = Reader(), decoder = PictureDecoder(budget: 1 << 20, read: { url, _ in reader(url) })
    let group = DispatchGroup()
    func ask(_ name: String, _ need: PictureDecoder.Need, waiting count: Int? = nil) {
        group.enter()
        Thread { _ = decoder.picture(at: file(name), for: need); group.leave() }.start()
        usleep(30_000)
    }
    reader.hold()
    ask("first", .thumbnail)
    reader.waitFor(1)
    ask("t1", .thumbnail); ask("t2", .thumbnail); ask("n1", .neighbor); ask("n2", .neighbor); ask("v", .viewer); ask("t2", .viewer)
    reader.go()
    check(group.wait(timeout: .now() + 5) == .success, "nobody waits for ever")
    check(reader.read == ["first", "t2", "v", "n1", "n2", "t1"], "the picture on show first, then its neighbors, then the thumbnails", "\(reader.read)")
}

// The formats that macOS reads together
do {
    let reader = Reader(), decoder = PictureDecoder(budget: 1 << 20, read: { url, _ in reader(url) })
    let group = DispatchGroup()
    func ask(_ name: String, _ need: PictureDecoder.Need, as format: String = "png") {
        group.enter()
        Thread { _ = decoder.picture(at: file(name, as: format), for: need); group.leave() }.start()
        usleep(30_000)
    }
    reader.hold()
    for n in 1...5 { ask("p\(n)", .neighbor) }
    check(reader.read == ["p1", "p2", "p3"], "three neighbors together", "\(reader.read)")
    ask("shown", .viewer)
    check(reader.read.last == "shown", "and the picture on show does not wait for them", "\(reader.read)")
    ask("slow1", .neighbor, as: "avif"); ask("slow2", .neighbor, as: "avif")
    check(reader.read.last == "slow1" && reader.most == 5, "nor does an AVIF, one at a time", "\(reader.read)")
    reader.go()
    check(group.wait(timeout: .now() + 5) == .success && reader.read.count == 8, "and everybody has their own", "\(reader.read)")
}

// The neighbors of a picture that is gone
do {
    let reader = Reader(), decoder = PictureDecoder(budget: 1 << 20, read: { url, _ in reader(url) })
    let group = DispatchGroup(), lock = NSLock()
    var kept: [String: Bool] = [:]
    func prepare(_ name: String, _ need: PictureDecoder.Need) {
        group.enter()
        Thread {
            let isKept = decoder.prepare(file(name), for: need)
            lock.lock(); kept[name] = isKept; lock.unlock()
            group.leave()
        }.start()
        usleep(30_000)
    }
    reader.hold()
    prepare("one", .viewer)
    reader.waitFor(1)
    prepare("two", .neighbor); prepare("three", .viewer)
    // Somebody is waiting for this one: it is read anyway, but after the others
    group.enter()
    var waited: CGImage?
    Thread { waited = decoder.picture(at: file("waited"), for: .viewer); group.leave() }.start()
    usleep(30_000)
    decoder.dropNeighbors()
    prepare("four", .viewer)
    reader.go()
    check(group.wait(timeout: .now() + 5) == .success && kept == ["one": true, "two": false, "three": false, "four": true], "what was being made ready leaves the line", "\(kept)")
    check(reader.read == ["one", "four", "waited"] && waited != nil, "and is not read, unless somebody is waiting for it", "\(reader.read)")
}

// The memory: 100 x 50 pixels are 20 kB
do {
    let reader = Reader(), decoder = PictureDecoder(budget: 45_000, read: { url, _ in reader(url) })
    _ = decoder.picture(at: file("m0"), for: .viewer)
    for n in 1...4 { _ = decoder.picture(at: file("m\(n)"), for: .neighbor) }
    let before = reader.read.count
    _ = decoder.picture(at: file("m0"), for: .viewer)
    _ = decoder.picture(at: file("m3"), for: .neighbor); _ = decoder.picture(at: file("m4"), for: .neighbor)
    check(reader.read.count == before, "the picture on show and the last neighbors stay in memory", "\(reader.read)")
    _ = decoder.picture(at: file("m1"), for: .neighbor)
    check(reader.read.count == before + 1, "the oldest neighbor has made room")
    decoder.rest(for: 0.05)
    usleep(300_000)
    _ = decoder.picture(at: file("m0"), for: .viewer)
    check(reader.read.count == before + 2, "the memory is free after the viewer has closed")
    decoder.rest(for: 0.1)
    _ = decoder.picture(at: file("m0"), for: .viewer)
    usleep(300_000)
    _ = decoder.picture(at: file("m0"), for: .viewer)
    check(reader.read.count == before + 2, "but not if it opens again")
}

// What opens small has its own pixels ready for the zoom, and nobody waits for them
do {
    let reader = Reader(), decoder = PictureDecoder(budget: 1 << 20, read: { url, _ in reader(url) })
    let photo = file("opened", as: "heic")
    check(PictureDecoder.opensSmall(photo) && !PictureDecoder.opensSmall(file("opened", as: "png")), "a HEIC opens small, and a PNG doesn't")
    check(decoder.ready(at: photo) == nil && reader.read.isEmpty, "asking what is ready reads nothing")
    decoder.prepare(photo, for: .viewer, isWhole: true)
    check(decoder.ready(at: photo) != nil && reader.read == ["opened"], "once prepared, its pixels are ready", "\(reader.read)")
    check(decoder.ready(at: photo, isHDR: true) == nil, "but not those of its HDR")
}

// Small copies
do {
    let copy = PictureDecoder.copy(of: picture(2000, 1000), side: 512)
    check(copy.map { [$0.width, $0.height] } == [512, 256] && copy?.colorSpace?.name == CGColorSpace.displayP3, "a small copy has the same shape and the same colors")
    check(PictureDecoder.copy(of: picture(20, 10), side: 512)?.width == 20, "a small image is not enlarged")
    check(PictureDecoder.copy(of: picture(2000, 1000, alpha: .premultipliedFirst), side: 512)?.alphaInfo == .premultipliedFirst, "and keeps its transparency")
}

// A real AVIF, written by macOS when it can, or given as the second argument
do {
    let source = CommandLine.arguments.count > 2 ? URL(fileURLWithPath: CommandLine.arguments[2]) : nil
    if let source {
        let start = Date()
        let image = PictureDecoder.decoded(source)
        let first = Date().timeIntervalSince(start)
        let again = Date()
        if let image { for _ in 0..<5 { _ = PictureDecoder.copy(of: image, side: 1024) } }
        let five = Date().timeIntervalSince(again)
        check(image != nil && image!.bitsPerComponent >= 8, "an AVIF is read", source.lastPathComponent)
        check(five < max(first * 2.5, 0.6), "five sizes cost less than reading it again", String(format: "%.2f s after %.2f s", five, first))
        print(String(format: "       %@: %.2f s to read it, %.3f s for each size", source.lastPathComponent, first, five / 5))
    }
}

print(failures == 0 ? "All the checks passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
