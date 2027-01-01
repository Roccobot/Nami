//
//  InAppSpeedChecks.swift
//  Not part of Nami: Tests/run_in_app_checks.py adds it to the throwaway copy of the app, next to
//  InAppChecks.swift. It checks that the files that take long to read are read once: for the thumbnail,
//  and then for every size of the zoom.
//

import Cocoa
import NamiConvertCore

extension InAppChecks {

    /// The checks of this file, by the name that the option --only gives them.
    static let speedParts: [(name: String, run: (ViewController) async -> Void)] = [("avif", avif), ("formats", formats), ("ready", ready), ("times", times)]

    /// Set by the option --files of run_in_app_checks.py: pictures of every format, to time them.
    private static let files = environment["NAMI_CHECKS_FILES"].map { URL(fileURLWithPath: $0) }

    /// Runs a conversion of photos of the samples and waits for its files.
    private static func convert(_ photos: [String], as format: OutputFormat, to target: URL, _ change: (inout Recipe) -> Void = { _ in }) async {
        let before = names(in: target).count
        var recipe = Recipe()
        recipe.output.format = format
        recipe.output.folderPath = target.path
        change(&recipe)
        _ = NamiConverter().convert(photos.map { folder.appendingPathComponent($0) }, recipe: recipe) { _ in }
        await wait(30) { names(in: target).count == before + photos.count }
        await wait(0.3)
    }

    /// The image on screen, in pixels of its own.
    private static func pixels(_ pane: ViewController) -> CGImage? {
        pane.largeImageView.imageView.image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    /// The largest difference between two images once they are small, on 255.
    private static func difference(_ a: CGImage?, _ b: CGImage?) -> Int { differences(a, b).max() ?? 255 }

    private static func differences(_ a: CGImage?, _ b: CGImage?) -> [Int] {
        func bytes(_ image: CGImage?) -> [UInt8]? {
            var bytes = [UInt8](repeating: 0, count: 24 * 16 * 4)
            guard let image, let context = CGContext(data: &bytes, width: 24, height: 16, bitsPerComponent: 8, bytesPerRow: 24 * 4,
                                                     space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: 24, height: 16))
            return bytes
        }
        guard let first = bytes(a), let second = bytes(b) else { return [255] }
        return zip(first, second).map { abs(Int($0) - Int($1)) }
    }

    private static func avif(_ pane: ViewController) async {
        let target = makeFolder("Slow"), photos = ["Large 1.jpg", "Large 2.jpg", "Large 3.jpg"], files = photos.map { $0.replacingOccurrences(of: ".jpg", with: ".avif") }
        await convert(photos, as: .libavif, to: target) { recipe in
            recipe.output.formats.libavif.speed = 10
            recipe.output.formats.libavif.depth = .ten
        }
        await show(target, in: pane, files: 3)
        func thumbnails() -> [NSImage?] {
            pane.fileDB.lock()
            defer { pane.fileDB.unlock() }
            return pane.fileDB.db[SortKeyDir(pane.fileDB.curFolder)]?.files.map { $0.1.getThumbFailed ? nil : $0.1.image } ?? []
        }
        await wait(20) { thumbnails().filter { $0 != nil }.count == 3 }
        let small = thumbnails().compactMap { $0?.cgImage(forProposedRect: nil, context: nil, hints: nil) }
        check(small.count == 3 && small.allSatisfy { max($0.width, $0.height) >= 256 && abs(Double($0.width) / Double($0.height) - 7000.0 / 4600) < 0.02 }, "avif: the thumbnails are there, with the right shape",
              small.map { "\($0.width) x \($0.height)" }.joined(separator: ", "))
        let originals = files.map { name in NSImage(contentsOf: target.appendingPathComponent(name))?.cgImage(forProposedRect: nil, context: nil, hints: nil) }
        check(originals.first??.bitsPerComponent == 10, "avif: the files have 10 bits", "\(originals.first??.bitsPerComponent ?? 0)")
        check(zip(small, originals).allSatisfy { difference($0, $1) <= 6 }, "avif: the thumbnails have the colors of the files", zip(small, originals).map { "\(difference($0, $1))" }.joined(separator: ", "))

        let decoder = PictureDecoder.shared
        // The thumbnails are on the disk: the grid fills again without reading the files
        ThumbStore.shared.settle()
        let once = decoder.filesRead, start = Date()
        ThumbImageProcessor.clearCache()
        pane.refreshAll([.all], needLoadThumbPriority: true)
        await wait(0.05)
        await wait(20) { thumbnails().filter { $0 != nil }.count == 3 }
        let again = thumbnails().compactMap { $0?.cgImage(forProposedRect: nil, context: nil, hints: nil) }
        check(again.count == 3 && decoder.filesRead == once, "avif: the thumbnails come back from the disk", String(format: "%d, %d files read, %.2f s", again.count, decoder.filesRead - once, Date().timeIntervalSince(start)))
        // The circles of the samples have the sharpest edges and colors there can be: a JPEG moves some of them
        func mean(_ a: CGImage, _ b: CGImage) -> Double { Double(differences(a, b).reduce(0, +)) / (24 * 16 * 3) }
        check(zip(again, small).allSatisfy { mean($0, $1) <= 2.5 && difference($0, $1) <= 16 && $0.width == $1.width }, "avif: as they were",
              zip(again, small).map { String(format: "%.1f", mean($0, $1)) + " and \(difference($0, $1)) at most, \($0.width) x \($0.height)" }.joined(separator: ", "))
        pane.handleUserRefresh()
        await wait(0.05)
        await wait(20) { thumbnails().filter { $0 != nil }.count == 3 }
        check(decoder.filesRead == once + 3, "avif: to refresh the folder by hand makes them again", "\(decoder.filesRead - once)")

        let before = decoder.filesRead
        await open(files[0], in: pane)
        let view = pane.largeImageView!
        await wait(15) { (pixels(pane)?.width ?? 0) > 1000 && decoder.filesRead == before + 3 }
        check(decoder.filesRead == before + 3, "avif: opening one reads it once, and its two neighbors once", "\(decoder.filesRead - before)")
        check(difference(pixels(pane), originals[0]) <= 6, "avif: the image has the colors of the file", "\(difference(pixels(pane), originals[0]))")

        // Every size of the zoom, up to the pixels of the file
        var slowest = 0.0, sizes: [Int] = [], worst = 0
        for ratio in [0.4, 0.5, 0.75, 1, 1.5, 0.3] {
            let old = pixels(pane), start = Date()
            view.zoom(to: ratio, around: CGPoint(x: view.bounds.midX, y: view.bounds.midY))
            pane.changeLargeImage(firstShowThumb: false, resetSize: false, triggeredByLongPress: false, isByZoom: true)
            let limit = Date().addingTimeInterval(5)
            // From 100% up it is the same image
            while ratio != 1.5, pixels(pane) === old, Date() < limit { await wait(0.01) }
            slowest = max(slowest, Date().timeIntervalSince(start))
            sizes.append(pixels(pane)?.width ?? 0)
            worst = max(worst, difference(pixels(pane), originals[0]))
        }
        check(decoder.filesRead == before + 3, "avif: no size of the zoom reads the file again", "\(decoder.filesRead - before)")
        check(slowest < 0.6, "avif: every size comes quickly", String(format: "%.2f s the slowest, %@ pixels wide", slowest, sizes.map(String.init).joined(separator: ", ")))
        check(sizes[3] == 7000 && sizes[4] == 7000 && sizes[0] < 7000, "avif: from 100% up the pixels are those of the file", sizes.map(String.init).joined(separator: ", "))
        check(worst <= 6, "avif: with the same colors at every size", "\(worst)")

        // The next one is ready, and a turn needs no reading
        pane.nextLargeImage(isShowReachEndPrompt: false)
        await wait(3) { shown(pane) == files[1] }
        await wait(0.5)
        check(difference(pixels(pane), originals[1]) <= 6, "avif: the next one is there", "\(shown(pane)), \(difference(pixels(pane), originals[1]))")
        view.actRotateR()
        await wait(1)
        check(pixels(pane).map { $0.height > $0.width } == true && decoder.filesRead == before + 3, "avif: turned without reading it again", "\(decoder.filesRead - before)")
        await closeImage(pane)
        await showSamples(in: pane)
    }

    /// Zooms the image on show and waits for its pixels. From 100% up they stay the same.
    private static func zoom(_ pane: ViewController, to ratio: Double) async -> Double {
        let view = pane.largeImageView!, old = pixels(pane), start = Date()
        view.zoom(to: ratio, around: CGPoint(x: view.bounds.midX, y: view.bounds.midY))
        pane.changeLargeImage(firstShowThumb: false, resetSize: false, triggeredByLongPress: false, isByZoom: true)
        let limit = Date().addingTimeInterval(20)
        while pixels(pane) === old, Date() < limit { await wait(0.005) }
        return Date().timeIntervalSince(start)
    }

    /// The other formats that take as long for every size: one reading is enough.
    private static func formats(_ pane: ViewController) async {
        let target = makeFolder("Formats"), photo = "Large 1.jpg"
        for format in [OutputFormat.png, .tiff, .heic] { await convert([photo], as: format, to: target) }
        let names = names(in: target)
        check(names.count == 3, "formats: three files", names.joined(separator: ", "))
        await show(target, in: pane, files: names.count)
        // Plain pixels: macOS makes a rough small copy of an image that comes from a JPEG
        let original = NSImage(contentsOf: folder.appendingPathComponent(photo))?.cgImage(forProposedRect: nil, context: nil, hints: nil).flatMap { PictureDecoder.copy(of: $0, side: 7000) }
        let decoder = PictureDecoder.shared
        for name in names {
            let before = decoder.filesRead
            await open(name, in: pane)
            await wait(15) { (pixels(pane)?.width ?? 0) > 1000 }
            await wait(2)
            // Read for its thumbnail, as the neighbor of another or after it has opened
            let ahead = decoder.filesRead
            check(decoder.ready(at: target.appendingPathComponent(name))?.width == 7000, "formats: the pixels of \(name) are ready for the zoom", "\(ahead - before) read")
            var slowest = 0.0, worst = difference(pixels(pane), original)
            for ratio in [0.4, 0.6, 0.5, 1, 0.3] {
                slowest = max(slowest, await zoom(pane, to: ratio))
                worst = max(worst, difference(pixels(pane), original))
                if ratio == 1 { check(pixels(pane)?.width == 7000, "formats: \(name) has its own pixels at 100%", "\(pixels(pane)?.width ?? 0)") }
            }
            check(decoder.filesRead == ahead, "formats: \(name) is read once", "\(decoder.filesRead - ahead) more, \(String(format: "%.2f", slowest)) s the slowest")
            check(worst <= 8, "formats: \(name) has the colors of the photo at every size", "\(worst)")
        }
        await closeImage(pane)
        await showSamples(in: pane)
    }

    private static func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
    }

    /// The image selected in the grid is ready before it opens, and the viewer looks ahead where it goes.
    private static func ready(_ pane: ViewController) async {
        let target = makeFolder("Ready")
        await convert(["Large 1.jpg", "Large 2.jpg", "Large 3.jpg"], as: .png, to: target)
        await show(target, in: pane, files: 3)
        await wait(20) { pane.loadImageTaskPool.getTaskNum() == 0 }
        await wait(1)
        let decoder = PictureDecoder.shared, grid = pane.collectionView!, before = decoder.filesRead
        func select(_ places: [Int]) {
            grid.deselectAll(nil)
            grid.selectItems(at: Set(places.map { IndexPath(item: $0, section: 0) }), scrollPosition: [])
        }
        select([0, 1])
        await wait(0.8)
        check(decoder.filesRead == before, "ready: with two images selected nothing is read", "\(decoder.filesRead - before)")
        select([1])
        await wait(5) { decoder.filesRead > before }
        await wait(1.5)
        check(decoder.filesRead == before + 1, "ready: the image selected alone is read", "\(decoder.filesRead - before)")
        let start = Date()
        pane.openLargeImage(IndexPath(item: 1, section: 0))
        await wait(5) { (pixels(pane)?.width ?? 0) > 1000 }
        let time = Date().timeIntervalSince(start)
        check(time < 0.15, "ready: and it opens at once", String(format: "%.3f s", time))
        await wait(3)
        check(decoder.filesRead == before + 3, "ready: then only its neighbors are read", "\(decoder.filesRead - before)")

        // A JPEG has to be ready at the size it opens at, that is not in the memory of the pixels
        await closeImage(pane)
        await showSamples(in: pane)
        await wait(20) { pane.loadImageTaskPool.getTaskNum() == 0 }
        await wait(1)
        LargeImageProcessor.clearCache()
        let place = names(pane).firstIndex(of: "Large 3.jpg") ?? 0
        select([place])
        await wait(2)
        let restart = Date(), blank = pixels(pane)
        pane.openLargeImage(IndexPath(item: place, section: 0))
        await wait(5) { pixels(pane) !== blank && (pixels(pane)?.width ?? 0) > 1000 }
        let again = Date().timeIntervalSince(restart)
        check(again < 0.1, "ready: a JPEG too, at its size", String(format: "%.3f s, %d pixels wide", again, pixels(pane)?.width ?? 0))
        await closeImage(pane)
        await show(target, in: pane, files: 3)
        await open("Large 2.png", in: pane)
        await wait(1)

        check(!pane.isGoingBack, "ready: the viewer looks ahead")
        pane.previousLargeImage(isShowReachEndPrompt: false)
        await wait(1)
        check(pane.isGoingBack, "ready: and behind when it goes back")
        pane.nextLargeImage(isShowReachEndPrompt: false)
        await wait(1)
        check(!pane.isGoingBack, "ready: and ahead again")
        await closeImage(pane)
        await showSamples(in: pane)
    }

    /// With the option --files: how long each of them takes to open and to zoom.
    private static func times(_ pane: ViewController) async {
        guard let files else { return }
        for name in names(in: files) {
            let target = makeFolder("Time of \(name)")
            try? FileManager.default.copyItem(at: files.appendingPathComponent(name), to: target.appendingPathComponent(name))
            await show(target, in: pane, files: 1)
            await wait(20) { pane.loadImageTaskPool.getTaskNum() == 0 }
            await wait(1)
            pane.collectionView.deselectAll(nil)
            let decoder = PictureDecoder.shared, before = decoder.filesRead, start = Date()
            pane.openLargeImage(IndexPath(item: 0, section: 0))
            let first = pixels(pane)
            await wait(20) { pixels(pane) !== first && (pixels(pane)?.width ?? 0) > 1000 }
            let opening = Date().timeIntervalSince(start)
            await wait(1)
            var steps: [String] = []
            for ratio in [0.35, 0.5, 1, 0.4] { steps.append(String(format: "%.0f", await zoom(pane, to: ratio) * 1000)) }
            check(shown(pane) == name, "times: \(name)", "")
            note(String(format: "%@: %.0f ms to open, %@ ms to zoom at 35, 50, 100 and 40%%, %d readings", name, opening * 1000, steps.joined(separator: ", "), decoder.filesRead - before))
            await closeImage(pane)
        }
        await showSamples(in: pane)
    }
}
