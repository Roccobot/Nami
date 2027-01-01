//
//  InAppPanelChecks.swift
//  Not part of Nami: Tests/run_in_app_checks.py adds it to the throwaway copy of the app, next to
//  InAppChecks.swift. It checks the tabs at the bottom of the window and the order they take, the
//  fields of the status bar that give way, the letters for the layouts and for the two sizes of the
//  zoom, an item held down, the volume above 100%, the question about a watermark without its file, and the images
//  without transparency, which stay so at every size.
//

import Cocoa
import NamiConvertCore
import NamiConvertUI

extension InAppChecks {

    /// The checks of this file, by the name that the option --only gives them.
    static let panelParts: [(name: String, run: (ViewController) async -> Void)] = [
        ("panels", panels), ("status", statusBar), ("letters", letters), ("hold", hold), ("volume", volume), ("watermark", watermark), ("solid", solid)
    ]

    // MARK: The tabs

    /// Another tab of a window, with its thumbnails listed.
    private static func addTab(to window: NSWindow, showing folder: URL, files: Int) async -> WindowController? {
        guard let controller = (NSApp.delegate as? AppDelegate)?.createNewWindow(folder.absoluteString), let made = controller.window else { return nil }
        if made.tabGroup !== window.tabGroup { window.addTabbedWindow(made, ordered: .above) }
        await wait(6) { controller.mainViewController.map { names($0).count } == files }
        await wait(0.6)
        return controller
    }

    private static func panels(_ pane: ViewController) async {
        guard let window = pane.view.window, let controller = window.windowController as? WindowController, let container = controller.paneContainer
        else { return check(false, "panels: the window is there") }
        let frame = window.frame, putBack = keeping([ToolbarHiding.key, ToolbarHiding.oldKey]), chosen = ToolbarHiding.isOn
        ToolbarHiding.isOn = false
        keepOffPointer(window)
        let first = makeFolder("Alpha", photos: ["A.jpg", "B.jpg"]), second = makeFolder("Beta", photos: ["A.jpg"]), third = makeFolder("Gamma", photos: ["A.jpg", "B.jpg", "C.jpg"])
        await show(first, in: pane, files: 2)
        func order() -> [String] { PanelOrder.panels(of: window).map { $0.title.components(separatedBy: " ").first ?? "" } }
        func strip(_ controller: WindowController) -> PanelStrip? { controller.panelStrip }
        check(container.panelBar == nil && strip(controller) == nil, "panels: a tab alone shows none")
        let room = window.contentLayoutRect.height, size = window.frame.size

        guard let beta = await addTab(to: window, showing: second, files: 1), let gamma = await addTab(to: window, showing: third, files: 3), let its = gamma.mainViewController, let behind = gamma.window
        else { return check(false, "panels: two more tabs open") }
        func all() -> [WindowController] { [controller, beta, gamma] }
        check(window.tabGroup?.windows.count == 3 && window.tabGroup === beta.window?.tabGroup && window.tabGroup === behind.tabGroup, "panels: they are in one group", "\(window.tabGroup?.windows.count ?? 0)")
        check(all().allSatisfy { strip($0)?.tabs.count == 3 && $0.paneContainer?.panelBar != nil }, "panels: over the thumbnails each has the bar with the three", all().map { "\(strip($0)?.tabs.count ?? 0)" }.joined(separator: ", "))
        check(all().allSatisfy { one in strip(one)?.tabs.filter(\.isChosen).map(\.panel) == [one.window] }, "panels: in each window its own tab is the one on show")
        check(strip(gamma)?.tabs.map(\.title) == PanelOrder.panels(of: window).map(\.title), "panels: with the names of the windows", strip(gamma)?.tabs.map(\.title).joined(separator: ", ") ?? "none")
        check(abs(behind.contentLayoutRect.height - room) <= 1 && behind.frame.size == size, "panels: the bar of macOS for the tabs takes no room", "\(behind.contentLayoutRect.height), before \(room)")
        if let bar = gamma.paneContainer?.panelBar, let content = behind.contentView {
            let place = bar.convert(bar.bounds, to: content), grid = its.view.convert(its.view.bounds, to: content)
            check(place.minY == 0 && place.width == content.bounds.width && place.height == PanelBar.height && grid.minY == PanelBar.height, "panels: the bar is at the bottom, as wide as the window, and the thumbnails above it", "\(place), \(grid)")
            check(gamma.isPointOnPanels(NSPoint(x: 200, y: 10)) && !gamma.isPointOnPanels(NSPoint(x: 200, y: 80)), "panels: a click on the bar is not for the thumbnails")
        }
        picture(root(of: behind), "panels-grid")
        checkMarksOfPanels(strip(gamma))

        // On an image they are a pill in the status bar
        await open("A.jpg", in: its)
        if let status = its.imageStatusBar, let pill = status.panelStrip {
            check(gamma.paneContainer?.panelBar == nil && pill.tabs.count == 3, "panels: over an image they are in the status bar, and the bar goes away")
            check(abs(pill.frame.midX - status.bounds.midX) <= 1, "panels: the pill is at the center", "\(pill.frame) of \(status.bounds.width)")
            check(gamma.isPointOnPanels(pill.convert(NSPoint(x: pill.bounds.midX, y: pill.bounds.midY), to: nil)), "panels: a click on the pill is not for the image")
            picture(root(of: behind), "panels-viewer")
        } else {
            check(false, "panels: over an image they are in the status bar")
        }
        ViewerOptions.showsStatusBar = false
        await wait(0.2)
        check(its.imageStatusBar?.isHidden == true && !gamma.isPointOnPanels(NSPoint(x: behind.frame.width / 2, y: 12)), "panels: with the status bar hidden the image has the whole window")
        ViewerOptions.showsStatusBar = true
        await closeImage(its)
        check(gamma.paneContainer?.panelBar?.strip.tabs.count == 3 && its.imageStatusBar?.panelStrip == nil, "panels: back to the thumbnails, back to the bar")

        // The order: macOS loses a tab on the way if it goes from one place to another in one step
        if let group = window.tabGroup {
            let start = group.windows
            group.selectedWindow = behind
            await wait(0.4)
            for turn in [[2, 0, 1], [1, 0, 2], [0, 2, 1], [2, 1, 0]] {
                let wanted = turn.map { start[$0] }
                PanelOrder.arrange(group, as: wanted)
                await wait(0.3)
                check(group.windows == wanted && group.selectedWindow === behind && behind.isVisible, "panels: they take the order \(turn), and the one on show stays",
                      "\(order().joined(separator: ", ")); on show \(group.selectedWindow?.title ?? "none"); visible \(group.windows.map(\.isVisible))")
                check(all().allSatisfy { strip($0)?.tabs.compactMap(\.panel) == wanted }, "panels: every window draws the order \(turn)")
            }
            PanelOrder.arrange(group, as: start)
        }

        // Out of the group, where it is dropped, and back in at a place
        if let window = beta.window, let area = window.screen?.visibleFrame {
            let drop = NSPoint(x: area.midX, y: area.minY + 90)
            PanelOrder.detach(window, at: drop)
            await wait(0.6)
            check((window.tabGroup?.windows.count ?? 1) == 1 && behind.tabGroup?.windows.count == 2 && window.isVisible, "panels: one leaves the group and is a window", "\(window.tabGroup?.windows.count ?? 1), \(behind.tabGroup?.windows.count ?? 0)")
            check(area.contains(window.frame) && window.frame.size == size && window.tabbingMode == .preferred, "panels: it is on the screen, as large as it was", "\(window.frame) in \(area)")
            check(strip(beta) == nil && strip(gamma)?.tabs.count == 2, "panels: alone it has no bar, and the others have theirs")
            PanelOrder.bring(window, to: behind, at: 1)
            await wait(0.6)
            check(behind.tabGroup?.windows.count == 3 && behind.tabGroup?.windows[1] === window && behind.tabGroup?.selectedWindow === window && strip(gamma)?.tabs.count == 3,
                  "panels: dropped on the bar of another window it goes back in, at that place", order().joined(separator: ", "))
        }

        // The menu of a tab
        if let strip = strip(beta), let tab = strip.tabs.first {
            let menu = strip.menu(of: tab)
            check(menu.items.filter { !$0.isSeparatorItem }.count == 3 && menu.items.allSatisfy { $0.isSeparatorItem || $0.isEnabled }, "panels: a tab has a menu", menu.items.map(\.title).joined(separator: " | "))
        }
        beta.window?.close()
        await wait(0.5)
        check(strip(gamma)?.tabs.count == 2, "panels: one that closes leaves the bar")
        behind.close()
        await wait(0.6)
        check(container.panelBar == nil && window.isVisible && container.splitView.frame.minY == 0, "panels: with one left the thumbnails have their room back")
        ToolbarHiding.isOn = chosen
        putBack()
        window.setFrame(frame, display: true)
        await wait(0.3)
    }

    /// The tabs answer to the pointer by themselves, all in one view.
    private static func checkMarksOfPanels(_ strip: PanelStrip?) {
        guard let strip = strip, let last = strip.tabs.last else { return check(false, "panels: there is a strip") }
        check(strip.hitTest(strip.superview?.convert(NSPoint(x: last.frame.midX, y: last.frame.midY), from: strip) ?? .zero) === strip, "panels: a click goes to the strip")
        check(strip.tabs.allSatisfy { $0.frame.minX >= 0 && $0.frame.maxX <= strip.bounds.maxX + 0.5 } && Set(strip.tabs.map { $0.frame.width.rounded() }).count == 1, "panels: the tabs fill it, all of one width", "\(strip.tabs.map(\.frame))")
    }

    // MARK: The status bar

    /// Narrower and narrower, the coordinates go first, then the other fields one at a time; nothing
    /// is ever over something else.
    private static func statusBar(_ pane: ViewController) async {
        guard let window = pane.view.window else { return check(false, "status: the window is there") }
        let frame = window.frame, place = makeFolder("Status", photos: ["A photo with a name of some length.jpg", "B.jpg"], videos: ["Clip.mp4"])
        await show(place, in: pane, files: 3)
        guard let tab = await addTab(to: window, showing: place, files: 3), let its = tab.mainViewController, let front = tab.window else { return check(false, "status: a second tab opens") }
        await open("A photo with a name of some length.jpg", in: its)
        guard let bar = its.imageStatusBar, let pill = bar.panelStrip else { return check(false, "status: the bar has the tabs") }
        let labels = bar.subviews.compactMap { $0 as? NSTextField }
        let coordinates = labels.first { $0.alignment == .right && $0.font?.fontDescriptor.symbolicTraits.contains(.bold) != true }
        func isShown(_ view: NSView?) -> Bool { view?.isHidden == false }
        var widths: [Int] = [], wrong: [String] = [], firstGone: [String] = []
        for width in stride(from: 1500, through: 480, by: -20) {
            bar.setFrameSize(NSSize(width: CGFloat(width), height: ImageStatusBar.height))
            let parts = bar.subviews.filter { !$0.isHidden && !($0 is NSBox) && ($0 as? NSTextField)?.stringValue.isEmpty != true || $0 === coordinates && isShown($0) }.sorted { $0.frame.minX < $1.frame.minX }
            for (one, next) in zip(parts, parts.dropFirst()) where one.frame.maxX > next.frame.minX + 0.5 { wrong.append("\(width): \(one.frame) and \(next.frame)") }
            if let last = parts.last, last.frame.maxX > CGFloat(width) { wrong.append("\(width): past the edge") }
            let gone = labels.filter { $0 !== coordinates && !$0.stringValue.isEmpty && $0.isHidden }.count
            if isShown(coordinates) { widths.append(width) }
            if isShown(coordinates), gone > 0 { firstGone.append("\(width)") }
            if !isShown(bar.infoButton) || !isShown(bar.annotateButton) || !isShown(pill) { wrong.append("\(width): a button is missing") }
        }
        check(wrong.isEmpty, "status: at every width nothing is over something else, and the buttons and the tabs stay", wrong.prefix(4).joined(separator: "; "))
        check(!widths.isEmpty && widths.last ?? 0 > 480 && firstGone.isEmpty, "status: the coordinates go before every other field", "on show down to \(widths.last ?? 0) points; \(firstGone.joined(separator: ", "))")
        bar.setFrameSize(NSSize(width: bar.superview?.bounds.width ?? 1000, height: ImageStatusBar.height))
        check(bar.infoButton.frame.maxX <= bar.dimensionsLabel.frame.minX && bar.annotateButton.frame.maxX <= bar.infoButton.frame.minX && pill.frame.maxX <= bar.annotateButton.frame.minX,
              "status: from the center, the tabs, Edit/Annotate, the information and the size in pixels")
        let wasOn = its.publicVar.isShowExif
        bar.infoButton.performClick(nil)
        check(its.publicVar.isShowExif == !wasOn, "status: the button shows the information")
        bar.infoButton.performClick(nil)
        check(its.publicVar.isShowExif == wasOn, "status: and hides it")
        await open("Clip.mp4", in: its)
        check(bar.annotateButton.isHidden && !bar.infoButton.isHidden, "status: a video has the information and no Edit/Annotate")
        await closeImage(its)
        front.close()
        await wait(0.6)
        window.setFrame(frame, display: true)
    }

    // MARK: Letters

    private static func letters(_ pane: ViewController) async {
        guard let window = pane.view.window else { return check(false, "letters: the window is there") }
        func press(_ character: String, _ modifiers: NSEvent.ModifierFlags = []) async {
            await wait(0.2)
            if let event = key(0, character, modifiers, in: window) { _ = pane.KeyShortcutManager(event: event) }
            await wait(0.5)
        }
        await show(makeFolder("Letters", photos: ["A.jpg", "B.jpg"]), in: pane, files: 2)
        let layout = pane.publicVar.profile.layoutType
        for (character, wanted) in [("g", LayoutType.grid), ("j", .justified), ("c", .waterfall), ("g", .grid)] {
            await press(character)
            check(pane.publicVar.profile.layoutType == wanted, "letters: \(character.uppercased()) over the thumbnails", "\(pane.publicVar.profile.layoutType)")
        }
        pane.switchLayout(to: layout)
        await wait(0.5)

        await open("A.jpg", in: pane)
        let large = pane.largeImageView!
        func percent() -> CGFloat { large.imageView.frame.width / large.customZoomSize().width * 100 }
        func isFitted() -> Bool { abs(large.imageView.frame.width - large.bounds.width) < 2 || abs(large.imageView.frame.height - large.bounds.height) < 2 }
        for (whole, real) in [("x", "z"), ("9", "0")] {
            await press(real)
            check(abs(percent() - 100) < 0.5, "letters: \(real.uppercased()) over an image is 100%", "\(percent())")
            large.zoom(direction: 1)
            await press(whole)
            check(isFitted(), "letters: \(whole.uppercased()) over an image fits it to the window", "\(large.imageView.frame) in \(large.bounds)")
        }
        await press("g")
        check(pane.publicVar.profile.layoutType == layout, "letters: G over an image leaves the layout of the thumbnails")
        await press("g")
        check(!pane.showsHDRImage, "letters: a photo without HDR has nothing for H")
        await closeImage(pane)
    }

    // MARK: An item held down

    private static func hold(_ pane: ViewController) async {
        await show(makeFolder("Hold", photos: ["A.jpg", "B.jpg", "C.jpg"], folders: ["Inside"]), in: pane, files: 4)
        guard let view = pane.collectionView, let item = view.item(at: IndexPath(item: 1, section: 0)) as? CustomCollectionViewItem else { return check(false, "hold: the thumbnails are there") }
        let start = NSPoint(x: 200, y: 200)
        func chosen() -> Int { view.selectionIndexPaths.count }
        view.deselectAll(nil)
        view.selectAll(nil)
        let whole = chosen()
        view.deselectAll(nil)
        view.selectionIndexPaths = [IndexPath(item: 1, section: 0)]
        item.selectAll(heldFrom: start, to: NSPoint(x: 212, y: 200))
        check(chosen() == 1, "hold: one that is being dragged selects nothing more", "\(chosen())")
        item.selectAll(heldFrom: start, to: NSPoint(x: 201, y: 201))
        check(chosen() == whole && whole >= 3, "hold: one held for a second selects what Command-A does", "\(chosen()) of \(whole)")
        check(CustomCollectionViewItem.holdDelay == 1, "hold: the wait is one second")
        view.deselectAll(nil)
    }

    // MARK: The volume of a video

    private static func volume(_ pane: ViewController) async {
        let large = pane.largeImageView!, putBack = keeping(["videoVolume", "videoVolumeBeforeMute"]), kept = globalVar.videoVolume
        await show(makeFolder("Loud", videos: ["Clip.mp4"]), in: pane, files: 1)
        await open("Clip.mp4", in: pane)
        for (wanted, got, player) in [(0.5, 0.5, 0.5), (1, 1, 1), (1.5, 1.5, 1), (2, 2, 1), (3, 2, 1), (-1, 0, 0), (1.25, 1.25, 1)] as [(Float, Float, Float)] {
            large.videoVolume = wanted
            check(abs(large.videoVolume - got) < 0.001 && abs((large.queuePlayer?.volume ?? -1) - player) < 0.001 && abs(globalVar.videoVolume - got) < 0.001, "volume: \(Int(wanted * 100))% asked for",
                  "\(large.videoVolume), the player at \(large.queuePlayer?.volume ?? -1), kept \(globalVar.videoVolume)")
        }
        large.adjustVolume(by: 0.1)
        check(abs(large.videoVolume - 1.35) < 0.001, "volume: the keys go on above 100%", "\(large.videoVolume)")
        let slider = every(large.videoControlsView).compactMap { $0 as? NSSlider }.first { $0.maxValue == 2 }
        check(slider.map { abs($0.doubleValue - 1.35) < 0.001 } == true, "volume: its slider goes to 200% and follows", "\(slider?.doubleValue ?? -1)")
        large.queuePlayer?.volume = 0.4
        await wait(0.2)
        check(abs(large.videoVolume - 0.4) < 0.001, "volume: turned down by someone else, it is not louder than the file", "\(large.videoVolume)")
        await closeImage(pane)
        globalVar.videoVolume = kept
        putBack()
    }

    // MARK: A watermark without its file

    /// The question is a sheet of the conversion window; Cancel goes back to it and converts nothing.
    private static func watermark(_ pane: ViewController) async {
        let putBack = keeping([BatchConvert.recipeKey])
        BatchConvert.shared.show()
        await wait(0.6)
        guard let controller = NSApp.windows.filter(\.isVisible).compactMap({ $0.windowController as? NamiConvertWindowController }).first, let window = controller.window
        else { return check(false, "watermark: the converter opens") }
        let model = controller.model, output = folder.deletingLastPathComponent().appendingPathComponent("Marked")
        model.recipe.output.destination = .folder
        model.recipe.output.folderPath = output.path
        model.recipe.watermark = ActionStep(.watermark, params: ["path": .text("")])
        model.add([folder.appendingPathComponent("Photo 1.jpg")])
        await wait(4) { !model.inputs.isEmpty && !model.isScanning }
        for path in ["", folder.path + "/Gone.png"] {
            model.recipe.watermark.params["path"] = .text(path)
            model.start()
            await wait(3) { window.attachedSheet != nil }
            guard let sheet = window.attachedSheet else { check(false, "watermark: a question comes before the conversion"); continue }
            sheet.alphaValue = 0
            let texts = every(sheet.contentView).compactMap { ($0 as? NSTextField)?.stringValue }.filter { !$0.isEmpty }, buttons = every(sheet.contentView).compactMap { $0 as? NSButton }.filter { !$0.title.isEmpty }
            check(buttons.count == 2 && !model.isRunning, "watermark: \(path.isEmpty ? "without a file" : "with one that is gone") the question comes before the conversion", "\(texts.joined(separator: " / ")) [\(buttons.map(\.title).joined(separator: ", "))]")
            check(texts.count == (path.isEmpty ? 1 : 2), "watermark: \(path.isEmpty ? "it is one line" : "it says which file is gone")")
            window.endSheet(sheet, returnCode: .alertSecondButtonReturn)
            await wait(0.6)
            check(window.attachedSheet == nil && !model.isRunning && !FileManager.default.fileExists(atPath: output.path), "watermark: Cancel goes back to the window and converts nothing")
        }
        window.close()
        await wait(0.4)
        putBack()
    }

    // MARK: Images without transparency

    /// Those with more than 8 bits per channel go through Core Image, which leaves the edges half empty
    /// if nobody tells it otherwise: then an image without transparency would get the checkerboard.
    private static func solid(_ pane: ViewController) async {
        let place = makeFolder("Solid"), space = CGColorSpace(name: CGColorSpace.displayP3)!, width = 1237, height = 831
        func draw(hole: Bool) -> CGImage? {
            let alpha = hole ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast
            let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: 0, space: space, bitmapInfo: alpha.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)
            context?.setFillColor(CGColor(colorSpace: space, components: [0.1, 0.1, 0.1, 1])!)
            context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
            // A light corner, the top left one: where it is after a turn says if the turn is right
            context?.setFillColor(CGColor(colorSpace: space, components: [0.9, 0.9, 0.9, 1])!)
            context?.fill(CGRect(x: 0, y: height / 2, width: width / 2, height: height - height / 2))
            if hole { context?.clear(CGRect(x: 300, y: 200, width: 400, height: 300)) }
            return context?.makeImage()
        }
        /// The corner that is light: 0 top left, then clockwise. In the middle of each quarter.
        func lightCorner(_ image: CGImage) -> Int? {
            var pixels = [UInt8](repeating: 0, count: 16)
            guard let context = CGContext(data: &pixels, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: 2, height: 2))
            let corners = [pixels[0], pixels[4], pixels[12], pixels[8]].map(Int.init)
            return corners.indices.max { corners[$0] < corners[$1] }
        }
        let kinds = [("public.png", "png"), ("public.tiff", "tif"), ("public.heic", "heic"), ("public.avif", "avif")]
        let writable = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        for (type, ending) in kinds where writable.contains(type) {
            for hole in [false, true] where !hole || ending == "png" || ending == "tif" {
                let file = place.appendingPathComponent(hole ? "Hole.\(ending)" : "Whole.\(ending)")
                guard let image = draw(hole: hole), let target = CGImageDestinationCreateWithURL(file as CFURL, type as CFString, 1, nil) else { check(false, "solid: \(file.lastPathComponent) is made"); continue }
                CGImageDestinationAddImage(target, image, nil)
                guard CGImageDestinationFinalize(target) else { check(false, "solid: \(file.lastPathComponent) is written"); continue }
                var seen: [String] = []
                for turn in 0..<4 {
                    for size in [nil, NSSize(width: 233.4, height: 156.8), NSSize(width: 403, height: 271)] as [NSSize?] {
                        guard let made = getResizedImageUsingCI(url: file, size: size, rotate: turn)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { seen.append("none"); continue }
                        if lightCorner(made) != turn { seen.append("turn \(turn), \(size.map { "\($0)" } ?? "whole"): the light corner is \(lightCorner(made) ?? -1)") }
                        if TransparencyFacts.hasTransparentPixel(made) != hole { seen.append("turn \(turn), \(size.map { "\($0)" } ?? "whole")") }
                    }
                }
                check(seen.isEmpty, "solid: \(file.lastPathComponent) \(hole ? "keeps its transparency" : "has none") at every size and turn", seen.joined(separator: "; "))
            }
        }
    }
}
