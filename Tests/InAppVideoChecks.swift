//
//  InAppVideoChecks.swift
//  Not part of Nami: Tests/run_in_app_checks.py adds it to the throwaway copy of the app, next to
//  InAppChecks.swift. It checks the zoom of the videos (VideoZoom.swift), in a folder of its own.
//

import Cocoa
import AVKit

extension InAppChecks {

    static func videoZoom(_ pane: ViewController) async {
        let large = pane.largeImageView!, navigator = large.navigator, bar = pane.imageStatusBar
        let videos = folder.deletingLastPathComponent().appendingPathComponent("Videos", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: videos, withIntermediateDirectories: true)
            try makeVideo(at: videos.appendingPathComponent("Grey.mp4"))
            // A phone held upright: the upper half of the frames is on the right
            try makeVideo(at: videos.appendingPathComponent("Phone.mp4"), transform: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 360, ty: 0), halves: true)
            // A WebM by another name: macOS doesn't play it. With its own, Nami would open it in another app
            try FileManager.default.copyItem(at: URL(fileURLWithPath: environment["NAMI_CHECKS_VIDEO"] ?? "/tmp/none.webm"), to: videos.appendingPathComponent("Web.mp4"))
        } catch { return check(false, "clip: the videos are drawn", "\(error)") }

        // As before any choice
        let defaults = UserDefaults.standard
        let keys = [MouseOptions.wheelKey, MouseOptions.magicMouseKey, MouseOptions.magicMouseAxisKey, TrackpadOptions.defaultsKey, ViewerOptions.pausesAtFitKey, ViewerOptions.pausesAtActualSizeKey]
        let kept = keys.map { defaults.object(forKey: $0) }
        let showsNavigator = ViewerOptions.showsNavigator, fitsWindow = pane.publicVar.isLargeImageFitWindow, edges = globalVar.clickEdgeToSwitchImage
        defer {
            for (key, value) in zip(keys, kept) { value == nil ? defaults.removeObject(forKey: key) : defaults.set(value, forKey: key) }
            ViewerOptions.showsNavigator = showsNavigator
            pane.publicVar.isLargeImageFitWindow = fitsWindow
            globalVar.clickEdgeToSwitchImage = edges
        }
        keys.forEach(defaults.removeObject)
        ViewerOptions.showsNavigator = true
        ViewerOptions.pausesAtFit = false
        ViewerOptions.pausesAtActualSize = false
        globalVar.clickEdgeToSwitchImage = false
        // Small images at actual size: not the videos
        pane.publicVar.isLargeImageFitWindow = false

        func view() -> NSView { large.videoView ?? NSView() }
        func player() -> NSRect { view().frame }
        func image() -> NSRect { large.imageView.frame }
        func follows() -> Bool { view().frame == large.imageView.getIntFrame() }
        func percent() -> CGFloat { image().width / large.customZoomSize().width * 100 }
        func isFitted(_ ratio: CGFloat) -> Bool {
            let view = large.bounds.size, wanted = min(view.width, view.height * ratio)
            return abs(player().width - wanted) < 2 && abs(player().midX - view.width / 2) < 1.5 && abs(player().midY - view.height / 2) < 1.5
        }
        // The same key twice in a tenth of a second counts once
        func press(_ code: UInt16, _ character: String) async {
            await wait(0.15)
            if let event = key(code, character, in: pane.view.window) { _ = pane.KeyShortcutManager(event: event) }
        }
        func scroll(lines: Int32 = 0, pixels: Int32 = 0, fingers: Int = 0, phase: Int64 = 0) {
            guard let source = CGEvent(scrollWheelEvent2Source: nil, units: lines != 0 ? .line : .pixel, wheelCount: 2, wheel1: lines + pixels, wheel2: 0, wheel3: 0) else { return }
            source.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
            // Not the keys held on the keyboard of this Mac
            source.flags = []
            guard let event = NSEvent(cgEvent: source) else { return }
            TrackpadFingers.now.read(count: fingers, at: event.timestamp)
            pane.handleScrollWheel(event)
            large.scrollWheel(with: event)
        }
        /// The press starts with the window in front, as when somebody uses it: the copy never has one.
        func asKeyWindow(_ body: () -> Void) {
            guard let method = class_getInstanceMethod(NSWindow.self, #selector(getter: NSWindow.isKeyWindow)) else { return body() }
            let answer: @convention(block) (NSWindow) -> Bool = { _ in true }
            let kept = method_setImplementation(method, imp_implementationWithBlock(answer))
            body()
            method_setImplementation(method, kept)
        }
        /// A press in the middle of the view that moves by this much, as the player gets it.
        func drag(by step: CGFloat, times: Int, holding seconds: Double = 0) async {
            var place = large.convert(CGPoint(x: large.bounds.midX, y: large.bounds.midY), to: nil)
            func send(_ kind: NSEvent.EventType) {
                guard let event = NSEvent.mouseEvent(with: kind, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                     windowNumber: large.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
                switch kind {
                case .leftMouseDown: view().mouseDown(with: event)
                case .leftMouseDragged: view().mouseDragged(with: event)
                default: view().mouseUp(with: event)
                }
            }
            asKeyWindow { send(.leftMouseDown) }
            if seconds > 0 { await wait(seconds) }
            for _ in 0..<times {
                place.x += step
                send(.leftMouseDragged)
            }
            send(.leftMouseUp)
            // Not a double click with the next one
            await wait(0.7)
        }
        func isPlaying() -> Bool { (large.queuePlayer?.rate ?? 0) > 0 }

        if !large.isHidden {
            pane.closeLargeImage(0)
            await wait(3) { large.isHidden }
            await wait(0.4)
        }
        pane.switchDirByDirection(direction: .zero, dest: videos.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).count == 3 }
        await wait(1)
        await open("Grey.mp4", in: pane)
        await wait(3) { large.canZoom && isPlaying() }
        await wait(0.5)

        // Zoom
        check(large.canZoom && follows() && isFitted(16 / 9), "clip: a small video opens fitted, in its own frame", "\(player()) in \(large.bounds)")
        let item = large.queuePlayer?.currentItem, fitted = image()
        await press(13, "w")
        check(image().width > fitted.width * 1.05 && follows() && (view().layer?.animationKeys() ?? []).isEmpty, "clip: 'W' zooms, and the player follows at once", "\(fitted) to \(player())")
        await press(1, "s")
        await press(1, "s")
        check(image().width < fitted.width * 0.99 && follows(), "clip: 'S' zooms back", "\(player())")
        await press(6, "z")
        check(abs(percent() - 100) < 0.5 && follows(), "clip: 'Z' goes to 100%", "\(percent())%")
        await press(7, "x")
        check(isFitted(16 / 9) && follows(), "clip: 'X' fits the window", "\(player())")
        scroll(lines: 1)
        check(image().width > fitted.width * 1.01 && follows(), "clip: the wheel zooms", "\(player())")
        await wait(1)
        check(image().width > fitted.width * 1.01 && follows(), "clip: and the zoom stays", "\(player())")
        await press(29, "0")
        check(abs(percent() - 100) < 0.5 && follows(), "clip: '0' goes to 100%", "\(percent())%")
        await press(25, "9")
        check(isFitted(16 / 9), "clip: '9' fits the window", "\(player())")
        for _ in 1...60 { large.zoom(direction: 1) }
        check(percent() > large.maxZoomRatio * 100 && percent() < large.maxZoomRatio * 125 && follows(), "clip: the zoom stops where it does for an image", "\(percent())%")
        check(item === large.queuePlayer?.currentItem && isPlaying(), "clip: the video goes on playing")

        // Navigator, fingers and drags on a video larger than the view
        await press(25, "9")
        large.zoom(direction: 1)
        large.zoom(direction: 1)
        large.zoom(direction: 1)
        check(!navigator.isHidden && navigator.image != nil && navigator.shown.width < navigator.pictureFrame.width, "clip: the navigator is there when the video is larger than the view", "\(navigator.shown) in \(navigator.pictureFrame)")
        var before = image()
        scroll(pixels: 12, fingers: 2, phase: 1)
        for _ in 1...5 { scroll(pixels: 12, fingers: 2, phase: 2) }
        scroll(pixels: 0, fingers: 2, phase: 4)
        check(image().size == before.size && image().minY != before.minY && follows(), "clip: two fingers on the trackpad move the video", "\(before) to \(image())")
        await wait(0.6)
        before = image()
        await drag(by: 10, times: 5)
        check(abs(image().minX - before.minX - 50) < 11 && image().minX > before.minX && follows() && isPlaying(), "clip: a drag moves the video and does not pause it", "\(before.minX) to \(image().minX), \(isPlaying() ? "playing" : "paused")")
        before = image()
        await drag(by: 0, times: 0)
        check(image() == before && !isPlaying(), "clip: a click pauses it")
        await drag(by: 0, times: 0)
        check(isPlaying(), "clip: and another one plays it again")
        await drag(by: 0, times: 0, holding: 0.8)
        check(abs(percent() - 100) < 0.5 && follows() && isPlaying(), "clip: a long press goes to 100% and does not pause it", "\(percent())%")
        await press(25, "9")
        before = image()
        await drag(by: 10, times: 5)
        check(image() == before, "clip: a drag leaves a video in view where it is")
        if !isPlaying() { large.pauseOrResumeVideo() }
        if let bar { await settledPicture(bar, "status-bar-clip") }

        // The pane gets smaller, and the background changes
        let window = pane.view.window, size = window?.contentView?.frame.size ?? .zero
        large.zoom100()
        large.determineBlackBg()
        check(abs(percent() - 100) < 0.5 && follows(), "clip: the background does not change the zoom", "\(percent())%")
        large.zoomFit()
        window?.setContentSize(NSSize(width: size.width + 60, height: size.height - 80))
        await wait(1)
        check(isFitted(16 / 9) && follows(), "clip: a fitted video fits the window that changes", "\(player()) in \(large.bounds)")
        window?.setContentSize(size)
        await wait(1)

        // Turned
        large.actRotateR()
        await wait(1.5)
        check(isFitted(9 / 16) && follows(), "clip: turned on its side it takes its new proportions", "\(player()) in \(large.bounds)")
        large.actRotateL()
        await wait(1.5)
        check(isFitted(16 / 9) && follows(), "clip: and back", "\(player())")

        // A phone held upright
        await open("Phone.mp4", in: pane)
        await wait(3) { large.canZoom && large.queuePlayer?.currentItem != nil }
        await wait(0.8)
        check(isFitted(9 / 16) && follows(), "clip: the video of a phone held upright is upright", "\(player())")
        /// The brightness in the middle of the four sides: left, right, top, bottom.
        func sides() -> (size: NSSize, light: [Int])? {
            guard let item = large.queuePlayer?.currentItem else { return nil }
            let generator = AVAssetImageGenerator(asset: item.asset)
            generator.appliesPreferredTrackTransform = true
            generator.videoComposition = item.videoComposition
            guard let picture = try? generator.copyCGImage(at: CMTime(value: 1, timescale: 2), actualTime: nil) else { return nil }
            let rep = NSBitmapImageRep(cgImage: picture), width = rep.pixelsWide, height = rep.pixelsHigh
            let places = [(20, height / 2), (width - 20, height / 2), (width / 2, 20), (width / 2, height - 20)]
            return (NSSize(width: width, height: height), places.map { Int((rep.colorAt(x: $0.0, y: $0.1)?.usingColorSpace(.sRGB)?.brightnessComponent ?? -1) * 100) })
        }
        for (turn, wanted) in [(0, "right"), (1, "bottom"), (2, "left"), (3, "top")] {
            if turn > 0 {
                large.actRotateR()
                await wait(1.2)
            }
            let seen = sides(), light = seen?.light ?? [0, 0, 0, 0]
            let isRight = wanted == "right" ? light[1] > 80 && light[0] < 20 : wanted == "left" ? light[0] > 80 && light[1] < 20
                : wanted == "bottom" ? light[3] > 80 && light[2] < 20 : light[2] > 80 && light[3] < 20
            let size = turn % 2 == 0 ? NSSize(width: 360, height: 640) : NSSize(width: 640, height: 360)
            check(isRight && seen?.size == size && isFitted(size.width / size.height), "clip: turned \(turn) times, its light half is on the \(wanted)", "\(seen?.size ?? .zero), \(light), \(player())")
        }
        large.actRotateR()
        await wait(1)

        // A video that macOS does not play: the notice while browsing. No other app opens here
        let hand = ExternalPlayer.hand
        var handed: [URL] = []
        ExternalPlayer.hand = { video, _ in handed.append(video) }
        defer { ExternalPlayer.hand = hand }
        pane.nextLargeImage(isShowReachEndPrompt: false, firstShowThumb: true)
        await wait(4) { !large.unsupportedVideoOverlay.isHidden }
        check(shown(pane) == "Web.mp4" && !large.unsupportedVideoOverlay.isHidden && handed.isEmpty, "clip: browsing to a video that Nami doesn't play shows the notice", "\(shown(pane)), \(handed.count) handed over")
        before = image()
        large.zoom(direction: 1)
        scroll(lines: 1)
        check(!large.canZoom && image() == before && navigator.isHidden, "clip: a video that Nami doesn't play has no zoom")
        let slider = every(bar).compactMap { $0 as? NSSlider }.first
        check(slider?.isHidden == true, "clip: nor has the status bar")

        // From the grid it goes to the player of the Mac, never to Nami itself
        let web = videos.appendingPathComponent("Web.mp4"), player = ExternalPlayer.app(for: web)
        print("the player of this Mac: \(player?.lastPathComponent ?? "none")")
        if player != nil {
            large.actOpenWithExternalPlayer()
            check(handed.map(\.lastPathComponent) == ["Web.mp4"], "clip: the button of the notice opens the player of the Mac")
        }
        pane.closeLargeImage(0)
        await wait(3) { large.isHidden }
        await wait(0.5)
        if player != nil, let place = names(pane).firstIndex(of: "Web.mp4") {
            let path = IndexPath(item: place, section: 0)
            await wait(5) { pane.collectionView.item(at: path) != nil }
            pane.openLargeImage(path)
            await wait(1)
            check(handed.count == 2 && large.isHidden, "clip: a video that Nami doesn't play opens from the grid in the player of the Mac", "\(handed.count) handed over, \(shown(pane)) in the large view")
        }

        // Back to the samples: nothing of the videos stays on the images
        pane.switchDirByDirection(direction: .zero, dest: folder.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).contains("Photo 2.jpg") }
        await wait(1)
        await open("Photo 2.jpg", in: pane)
        await wait(0.5)
        check(large.canZoom && !large.isVideoViewVisible && !large.imageView.isHidden && slider?.isHidden == false, "clip: the photo after the videos is the photo")
    }
}
