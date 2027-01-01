//
//  InAppChecks.swift
//  Not part of Nami: Tests/run_in_app_checks.py adds it to a throwaway copy of the app, which
//  drives its own large view from the inside, with a window that nobody sees. It draws the photos,
//  the video and the SVG it needs. It also opens the conversion window, as invisible as the other,
//  and converts two photos with it. The checks of the windows and of the texts on screen are in
//  InAppInterfaceChecks.swift, those of what is around the pictures in InAppWindowChecks.swift and in
//  InAppPanelChecks.swift, those of Edit/Annotate in InAppAnnotateChecks.swift, those of what has to be
//  quick in InAppSpeedChecks.swift.
//

import AVFoundation
import Cocoa
import NamiConvertCore
import NamiConvertUI
import UniformTypeIdentifiers

@MainActor
enum InAppChecks {
    static let environment = ProcessInfo.processInfo.environment
    /// The folder shown, the untouched copies of its files, and the file for the results.
    static let folder = URL(fileURLWithPath: environment["NAMI_CHECKS_FOLDER"] ?? "/tmp/none")
    private static let samples = URL(fileURLWithPath: environment["NAMI_CHECKS_SAMPLES"] ?? "/tmp/none")
    private static let report = URL(fileURLWithPath: environment["NAMI_CHECKS_REPORT"] ?? "/tmp/none.txt")
    /// Set by the option --window of run_in_app_checks.py: the folder for the pictures of the
    /// conversion window. Only the conversion window is checked then.
    private static let pictures = environment["NAMI_CHECKS_WINDOW"].map { URL(fileURLWithPath: $0) }
    private static let start = Date()
    private static var checks = 0, failures = 0

    // MARK: Tools

    static func note(_ text: String) {
        let line = Data((String(format: "%6.2f  ", Date().timeIntervalSince(start)) + text + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: report) {
            handle.seekToEndOfFile()
            handle.write(line)
            try? handle.close()
        } else {
            try? line.write(to: report)
        }
    }

    static func check(_ passed: Bool, _ name: String, _ detail: String = "") {
        checks += 1
        if !passed { failures += 1 }
        note((passed ? "ok      " : "FAILED  ") + name + (detail.isEmpty ? "" : "  [\(detail)]"))
    }

    static func wait(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
    }

    @discardableResult
    static func wait(_ limit: Double, until isDone: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(limit)
        while Date() < end {
            if isDone() { return true }
            await wait(0.05)
        }
        return isDone()
    }

    /// The files of the folder shown, in the order of the grid.
    static func names(_ pane: ViewController) -> [String] {
        pane.fileDB.lock()
        defer { pane.fileDB.unlock() }
        return pane.fileDB.db[SortKeyDir(pane.fileDB.curFolder)]?.files.map { URL(string: $0.1.path)?.lastPathComponent ?? $0.1.path } ?? []
    }

    static func shown(_ pane: ViewController) -> String {
        pane.largeImageView.isHidden ? "nothing" : URL(string: pane.largeImageView.file.path)?.lastPathComponent ?? "nothing"
    }

    static func open(_ name: String, in pane: ViewController) async {
        if !pane.largeImageView.isHidden {
            pane.closeLargeImage(0)
            await wait(3) { pane.largeImageView.isHidden }
            await wait(0.4)
        }
        await wait(5) { names(pane).contains(name) }
        guard let place = names(pane).firstIndex(of: name) else { return check(false, "open \(name)", "not listed") }
        let path = IndexPath(item: place, section: 0)
        pane.collectionView.scrollToItems(at: [path], scrollPosition: .centeredVertically)
        await wait(5) { pane.collectionView.item(at: path) != nil }
        pane.openLargeImage(path)
        await wait(1.2)
        check(shown(pane) == name, "open \(name)", shown(pane))
    }

    /// A key pressed in a window, as macOS would send it.
    static func key(_ code: UInt16, _ characters: String, _ modifiers: NSEvent.ModifierFlags = [], in window: NSWindow?) -> NSEvent? {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
                         windowNumber: window?.windowNumber ?? 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                         isARepeat: false, keyCode: code)
    }

    /// Runs something while Nami takes a window for the one with the keyboard: the copy is never
    /// the app in front, so it has none of its own.
    static func withKeyWindow<T>(_ window: NSWindow?, _ body: () -> T) -> T {
        guard let method = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.keyWindow)) else { return body() }
        let answer: @convention(block) (NSApplication) -> NSWindow? = { _ in window }
        let kept = method_setImplementation(method, imp_implementationWithBlock(answer))
        defer { method_setImplementation(method, kept) }
        return body()
    }

    /// Puts a sample in the folder in one step, as an app that saves a file does.
    private static func put(_ sample: String, as name: String, in target: URL = folder) {
        let partial = folder.deletingLastPathComponent().appendingPathComponent("partial-" + name)
        try? FileManager.default.removeItem(at: partial)
        try? FileManager.default.copyItem(at: samples.appendingPathComponent(sample), to: partial)
        _ = rename(partial.path, target.appendingPathComponent(name).path)
    }

    private static func remove(_ name: String) {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
    }

    /// Waits for Nami to notice the change by itself.
    private static func listing(_ pane: ViewController, has name: String? = nil, lacks missing: String? = nil) async {
        await wait(6) { (name.map { names(pane).contains($0) } ?? true) && (missing.map { !names(pane).contains($0) } ?? true) }
        await wait(1.3)
    }

    // MARK: Samples

    private static func makeSamples() throws {
        for directory in [folder, samples] { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        for number in 1...6 { try drawPhoto(number, width: 1500, height: number == 5 ? 846 : 1000).write(to: samples.appendingPathComponent("Photo \(number).jpg")) }
        for number in 1...3 { try drawPhoto(number + 6, width: 7000, height: 4600).write(to: samples.appendingPathComponent("Large \(number).jpg")) }
        try drawSVG().write(to: samples.appendingPathComponent("Drawing.svg"), atomically: true, encoding: .utf8)
        try makeVideo(at: samples.appendingPathComponent("Clip.mp4"))
        for name in try FileManager.default.contentsOfDirectory(atPath: samples.path) {
            try FileManager.default.copyItem(at: samples.appendingPathComponent(name), to: folder.appendingPathComponent(name))
        }
    }

    /// Discs of every size on a color of its own: the seed gives each number the same photo every time.
    private static func drawPhoto(_ number: Int, width: Int, height: Int) throws -> Data {
        var seed = UInt64(number) &* 0x9E37_79B9_7F4A_7C15
        func random(_ limit: Double) -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 33) / Double(1 << 31) * limit
        }
        let data = NSMutableData()
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let target = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        context.setFillColor(NSColor(hue: Double(number) / 10, saturation: 0.6, brightness: 0.8, alpha: 1).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for _ in 0..<1500 {
            let side = 4 + random(Double(width) / 12)
            context.setFillColor(red: random(1), green: random(1), blue: random(1), alpha: 0.6)
            context.fillEllipse(in: CGRect(x: random(Double(width)), y: random(Double(height)), width: side, height: side))
        }
        CGImageDestinationAddImage(target, context.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(target) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }

    private static func drawSVG() -> String {
        let paths = (0..<1500).map { number in
            "<path d=\"M\(number % 50 * 24) \(number / 50 * 26 + 20)q12 -24 24 0t24 0\" fill=\"none\" stroke=\"#\(String(format: "%06X", number * 9973 % 0xFFFFFF))\" stroke-width=\"3\"/>"
        }
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 1200 800\">\(paths.joined())</svg>"
    }

    /// Twelve seconds, 640 by 360, of a grey that changes at every frame; with `halves`, one second
    /// with the upper half white and the lower one black. `transform` is the direction that a
    /// phone writes next to the frames.
    static func makeVideo(at url: URL, transform: CGAffineTransform = .identity, halves: Bool = false, place: String? = nil) throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: place == nil ? .mp4 : .mov)
        if let place = place {
            let item = AVMutableMetadataItem()
            item.identifier = .quickTimeMetadataLocationISO6709
            item.dataType = kCMMetadataDataType_QuickTimeMetadataLocation_ISO6709 as String
            item.value = place as NSString
            writer.metadata = [item]
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 640, AVVideoHeightKey: 360])
        input.transform = transform
        let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 640, kCVPixelBufferHeightKey as String: 360])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for number in 0..<(halves ? 30 : 360) {
            while !input.isReadyForMoreMediaData { usleep(1000) }
            var frame: CVPixelBuffer?
            guard let pool = frames.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &frame) == kCVReturnSuccess, let frame,
                  CVPixelBufferLockBaseAddress(frame, []) == kCVReturnSuccess, let bytes = CVPixelBufferGetBaseAddress(frame) else { break }
            let size = CVPixelBufferGetDataSize(frame), half = CVPixelBufferGetBytesPerRow(frame) * 180
            memset(bytes, halves ? 0 : Int32(number % 256), size)
            if halves { memset(bytes, 255, half) }
            CVPixelBufferUnlockBaseAddress(frame, [])
            frames.append(frame, withPresentationTime: CMTime(value: CMTimeValue(number), timescale: 30))
        }
        input.markAsFinished()
        let isFinished = DispatchSemaphore(value: 0)
        writer.finishWriting { isFinished.signal() }
        isFinished.wait()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    // MARK: What is on screen

    private struct Look {
        var name: String, frame: NSRect, rotation: Int, isMirrored: Bool, size: NSSize
    }

    private static func look(_ pane: ViewController) -> Look {
        let view = pane.largeImageView.imageView!
        return Look(name: shown(pane), frame: view.frame, rotation: pane.largeImageView.file.rotate,
                    isMirrored: view.isMirroredH, size: view.image?.size ?? .zero)
    }

    private static func ratio(_ size: NSSize) -> Double { size.width / max(size.height, 1) }

    /// The same file with the same zoom, rotation and mirroring, at the place it has now in the list.
    private static func checkUnchanged(_ before: Look, _ pane: ViewController, _ event: String) {
        let now = look(pane), place = names(pane).firstIndex(of: before.name) ?? -1
        check(now.name == before.name, "\(event): same file", now.name)
        check(now.frame == before.frame, "\(event): same zoom", "\(before.frame) then \(now.frame)")
        check(now.rotation == before.rotation && now.isMirrored == before.isMirrored, "\(event): same rotation and mirroring")
        check(now.size == before.size, "\(event): same picture", "\(before.size) then \(now.size)")
        check(pane.currLargeImagePos == place, "\(event): right place in the list", "\(pane.currLargeImagePos) of \(place)")
        check(pane.collectionView.selectionIndexPaths.map(\.item) == [place], "\(event): selected in the grid")
    }

    // MARK: Checks

    static func run(in openWindow: () -> WindowController?) {
        do { try makeSamples() } catch { check(false, "the samples are drawn", "\(error)") }
        let window = openWindow()
        Task { @MainActor in
            if let pane = window?.mainViewController {
                await wait(8) { names(pane).count == 11 }
                await wait(1.5)
                check(names(pane) == ["Clip.mp4", "Drawing.svg"] + (1...3).map { "Large \($0).jpg" } + (1...6).map { "Photo \($0).jpg" },
                      "every sample is listed, sorted by name", names(pane).joined(separator: ", "))
                if let pictures = pictures {
                    await conversionWindow(pane, picturesIn: pictures)
                } else {
                    // The option --only runs some of these alone
                    let wanted = environment["NAMI_CHECKS_ONLY"].map { Set($0.split(separator: ",").map(String.init)) }
                    let parts: [(name: String, run: (ViewController) async -> Void)] = [
                        ("conversion", conversion), ("return", commandReturn), ("photo", photo), ("saved", savedAgain), ("loading", stillLoading), ("scrolls", scrolls),
                        ("video", video), ("clip", videoZoom), ("other-video", { _ in otherVideo() }), ("vector", vector), ("deleted", deleted), ("trashed", trashed), ("sidebar", sidebar), ("one", onlyOne)
                    ] + interfaceParts + windowParts + panelParts + annotateParts + speedParts
                    if let unknown = wanted?.subtracting(parts.map(\.name)), !unknown.isEmpty { check(false, "no checks with this name", unknown.sorted().joined(separator: ", ")) }
                    for part in parts where wanted?.contains(part.name) != false { await part.run(pane) }
                }
            } else {
                check(false, "the window opens")
            }
            note("done: \(checks) checks, \(failures) failed")
            NSApp.terminate(nil)
        }
    }

    /// With --service-launch the copy is started as macOS starts an app to run one of its services:
    /// the preview of the Finder service comes without a browser window, and closing it quits.
    static func serviceLaunch() {
        Task { @MainActor in
            let delegate = NSApp.delegate as? AppDelegate
            func hasNoBrowserWindow() -> Bool { delegate?.windowControllers.isEmpty == true && globalVar.windowNum == 0 }
            check(hasNoBrowserWindow(), "service launch: no browser window opens at the start")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent("Drawing.svg")
            try? drawSVG().write(to: file, atomically: true, encoding: .utf8)
            let pasteboard = NSPasteboard.withUniqueName()
            pasteboard.writeObjects([file as NSURL])
            var error = NSString()
            FinderPreview.shared.previewInNami(pasteboard, userData: nil, error: &error)
            pasteboard.releaseGlobally()
            await wait(4) { FinderPreview.shared.panel?.isVisible == true }
            check(FinderPreview.shared.panel?.isVisible == true && hasNoBrowserWindow(), "service launch: the preview panel is the only window")
            // Longer than the browser window waits for the request of the service
            await wait(4)
            check(FinderPreview.shared.panel?.isVisible == true && hasNoBrowserWindow(), "service launch: the browser window stays closed once the request has come")
            globalVar.terminateAfterLastWindowClosed = true
            note("done: \(checks) checks, \(failures) failed")
            // The panel is the last window: the script sees the app quit
            FinderPreview.shared.panel?.close()
        }
    }

    /// File > Convert...: the menu items, the window on the selection, the language of its
    /// texts, photos and a drawing written as WebP and JPEG XL from inside the app, and the recipe
    /// left for the next window. The recipe NamiDbg had before is put back at the end.
    private static func conversion(_ pane: ViewController) async {
        let kept = UserDefaults.standard.data(forKey: BatchConvert.recipeKey)
        UserDefaults.standard.removeObject(forKey: BatchConvert.recipeKey)
        defer {
            if let kept = kept {
                UserDefaults.standard.set(kept, forKey: BatchConvert.recipeKey)
            } else {
                UserDefaults.standard.removeObject(forKey: BatchConvert.recipeKey)
            }
        }
        func controllers() -> [NamiConvertWindowController] {
            NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? NamiConvertWindowController }
        }

        let item = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items).first { $0.action == #selector(BatchConvert.convertSelection(_:)) }
        check(item?.title == BatchConvert.menuTitle, "File > Convert... is in the menu", item?.title ?? "no item")
        check(item?.keyEquivalent == "u" && item?.keyEquivalentModifierMask == [.command], "File > Convert... has Command-U",
              "\(item?.keyEquivalent ?? "no key") with modifiers \(item?.keyEquivalentModifierMask.rawValue ?? 0)")
        // AppKit leaves a second item with the keys of another without any: the keys are of this item alone.
        let sameKeys = BatchConvert.everyItem(of: NSApp.mainMenu).filter { $0.keyEquivalent == "u" && $0.keyEquivalentModifierMask == [.command] }
        check(sameKeys.count == 1, "no other item of the menus has Command-U", sameKeys.map(\.title).joined(separator: ", "))
        check(BatchConvert.menuTitle == (Bundle.main.preferredLocalizations.first == "it" ? "Converti…" : "Convert…"), "the menu item is short", BatchConvert.menuTitle)
        let below = item.flatMap { found in found.menu.flatMap { $0.item(at: $0.index(of: found) + 1) } }
        check(below?.action == #selector(Annotate.editSelection(_:)), "File > Convert... is right above Edit/Annotate...", below?.title ?? "nothing below")

        // A video and an SVG are selected with two photos: the list takes the photos and the drawing.
        let wanted = ["Clip.mp4", "Drawing.svg", "Photo 1.jpg", "Photo 2.jpg"]
        pane.collectionView.selectionIndexPaths = Set(wanted.compactMap { names(pane).firstIndex(of: $0) }.map { IndexPath(item: $0, section: 0) })
        let selected = pane.publicVar.selectedUrls()
        check(selected.map(\.lastPathComponent) == wanted, "the selection is read in the order of the grid", selected.map(\.lastPathComponent).joined(separator: ", "))
        let offered = BatchConvert.shared.contextMenuItem(for: selected)
        check(offered?.isEnabled == true && offered?.title == BatchConvert.menuTitle, "the context menu offers the conversion for photos", offered?.title ?? "no item")
        check(BatchConvert.shared.contextMenuItem(for: selected.filter { $0.pathExtension == "mp4" }) == nil,
              "the context menu has no conversion for a video")
        check(BatchConvert.shared.contextMenuItem(for: selected.filter { $0.pathExtension == "svg" }) != nil,
              "the context menu offers the conversion for an SVG")

        // A Finder alias stands for what it points to, as in the browser.
        let aliases = folder.deletingLastPathComponent().appendingPathComponent("aliases")
        try? FileManager.default.createDirectory(at: aliases, withIntermediateDirectories: true)
        let toPhoto = aliases.appendingPathComponent("A photo"), toFolder = aliases.appendingPathComponent("A folder")
        for (alias, target) in [(toPhoto, selected[2]), (toFolder, folder)] {
            if let data = try? target.bookmarkData(options: .suitableForBookmarkFile) { try? URL.writeBookmarkData(data, to: alias) }
        }
        let pointed = BatchConvert.resolvingAliases([toPhoto, toFolder, selected[0]])
        check(pointed.map(\.lastPathComponent) == ["Photo 1.jpg", folder.lastPathComponent, "Clip.mp4"] && pointed[1].hasDirectoryPath,
              "an alias stands for the photo or the folder it points to", pointed.map(\.path).joined(separator: ", "))
        check(BatchConvert.shared.contextMenuItem(for: [toPhoto]) != nil && BatchConvert.shared.contextMenuItem(for: [toFolder]) != nil,
              "the context menu offers the conversion for an alias of a photo and of a folder")

        // The browser and the viewer give the items of their context menu a target of their own:
        // the conversion item keeps its own, and its action opens the window on the selection.
        let menu = NSMenu()
        menu.autoenablesItems = false
        if let convert = BatchConvert.shared.contextMenuItem(for: selected) { menu.addItem(convert) }
        menu.addItem(withTitle: "Another item", action: nil, keyEquivalent: "")
        BatchConvert.setTarget(pane, forItemsOf: menu)
        check(menu.items.count == 2 && menu.items[0].target === BatchConvert.shared && menu.items[1].target === pane,
              "the conversion item of a context menu keeps its target")
        if menu.items.count == 2 { menu.performActionForItem(at: 0) }
        guard let controller = controllers().first else { return check(false, "the conversion item of a context menu opens the conversion window") }
        let model = controller.model
        await wait(10) { !model.isScanning && model.inputs.count == 3 }
        check(model.inputs.map(\.url.lastPathComponent) == ["Drawing.svg", "Photo 1.jpg", "Photo 2.jpg"] && model.ignoredCount == 1,
              "the conversion window lists the drawing and the two photos, and counts the video",
              "\(model.inputs.map(\.url.lastPathComponent)), \(model.ignoredCount) left out")
        // The window opens as large as the screen in use lets it.
        if let window = controller.window, let screen = window.screen ?? NSScreen.main {
            check(window.frame.width >= screen.visibleFrame.width - 2 && window.frame.height >= screen.visibleFrame.height - 2,
                  "the conversion window fills the screen in use", "\(window.frame.size) of \(screen.visibleFrame.size)")
        }
        check(model.tab == .options && model.panel == .actions, "the conversion window opens on the options and on the actions")
        check(model.selectedInputs == Set(model.inputs.prefix(1).map(\.url)), "the first file of the list is selected, for its picture")
        // The Finder stays closed: the folders it would show are noted.
        final class Folders { var shown: [URL] = [] }
        let folders = Folders()
        model.openFolder = { folders.shown.append($0) }
        check(controller.window?.tabbingMode == .disallowed && controller.window?.tabGroup?.windows.count ?? 1 == 1, "the conversion window is not a tab")

        // Command-Return belongs to the window, where it starts the conversion.
        let convertKey = key(36, "\r", .command, in: controller.window)
        check(convertKey?.window === controller.window && convertKey.map { pane.KeyShortcutManager(event: $0) === $0 } == true && pane.largeImageView.isHidden,
              "Command-Return in the conversion window goes through to it")
        settingsFromTheKeyboard(controller.window, pane)

        // The texts of the module follow the language of Nami, whichever it is.
        let language = Bundle.main.preferredLocalizations.first ?? "none"
        var texts: Bundle?
        for name in ["NamiConvert_NamiConvertUI", "NamiConvert_NamiConvertCore"] {
            let bundle = Bundle.main.url(forResource: name, withExtension: "bundle").flatMap { Bundle(url: $0) }
            check(bundle?.preferredLocalizations.first == language, "\(name): texts in the language of Nami (\(language))", bundle?.preferredLocalizations.first ?? "no bundle")
            if name.hasSuffix("UI") { texts = bundle }
        }
        let title = controller.window?.title ?? ""
        check(!title.isEmpty && title != "window.title" && title == texts?.localizedString(forKey: "window.title", value: nil, table: nil),
              "the conversion window has its title", title)

        // A number being typed is in the recipe before the field is left: Convert finds it.
        model.recipe.resize = Recipe.noResize
        model.panel = .resize
        func fields(_ view: NSView?) -> [NSTextField] { (view as? NSTextField).map { [$0] } ?? (view?.subviews ?? []).flatMap(fields) }
        func widthField() -> NSTextField? { fields(controller.window?.contentView).first { $0.isEditable && $0.stringValue == "1920" } }
        await wait(5) { widthField() != nil }
        if let field = widthField(), controller.window?.makeFirstResponder(field) == true, let editor = field.currentEditor() as? NSTextView {
            editor.selectAll(nil)
            editor.insertText("800", replacementRange: editor.selectedRange())
            await wait(3) { model.recipe.resize.number("width") == 800 }
        }
        check(model.recipe.resize.number("width") == 800, "a width being typed is already in the recipe",
              "\(model.recipe.resize.number("width")), \(fields(controller.window?.contentView).filter(\.isEditable).map(\.stringValue))")
        controller.window?.makeFirstResponder(nil)
        check(model.recipe.resize.isEnabled, "a value of the resize being typed turns it on")
        model.recipe.resize = Recipe.noResize
        model.panel = .actions

        // WebP goes through the libwebp Nami already links, JPEG XL through the libjxl of the module.
        // The drawing is drawn by the renderer of the viewer, 2048 pixels on its longest side.
        let output = folder.deletingLastPathComponent().appendingPathComponent("converted")
        for (format, type) in [(OutputFormat.webp, UTType.webP.identifier), (.jpegXL, "public.jpeg-xl")] {
            model.recipe.output.destination = .folder
            model.recipe.output.folderPath = output.path
            model.recipe.output.format = format
            model.tab = .origin
            model.start(askingConflicts: false)
            check(model.tab == .destination, "a batch shows the files being written")
            await wait(120) { !model.isRunning && model.summary != nil }
            check(model.summary?.converted == 3 && model.summary?.failed == 0, "a drawing and two photos become \(format.rawValue) inside the app",
                  model.inputs.map { "\($0.status)" }.joined(separator: ", "))
            let written = model.inputs.compactMap(\.output)
            let read = written.compactMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }
            check(written.count == 3 && read.count == 3 && read.allSatisfy { CGImageSourceGetType($0) as String? == type && CGImageSourceGetCount($0) == 1 },
                  "the \(format.rawValue) files are read back as such", read.map { CGImageSourceGetType($0) as String? ?? "unknown" }.joined(separator: ", "))
            let drawn = read.first.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
            let sides = [kCGImagePropertyPixelWidth, kCGImagePropertyPixelHeight].map { (drawn?[$0] as? NSNumber)?.intValue ?? 0 }
            check(sides.max() == VectorImages.inputLongestSide && (sides.min() ?? 0) > 0, "the drawing is \(VectorImages.inputLongestSide) pixels on its longest side",
                  "\(sides)")
            check(model.inputs.allSatisfy { $0.progress == 1 }, "every file of the batch shows its progress to the end")
            check(folders.shown.map(\.standardizedFileURL.path) == [output.standardizedFileURL.path], "the folder of the results is shown at the end",
                  folders.shown.map(\.path).joined(separator: ", "))
            folders.shown.removeAll()
        }

        // A selection with nothing to convert leaves the files of the batch and their results.
        BatchConvert.shared.show(adding: selected.filter { $0.pathExtension == "mp4" })
        check(model.inputs.count == 3 && model.summary?.converted == 3 && model.ignoredCount == 1,
              "a video leaves the results of the batch that has ended", "\(model.inputs.count) files, \(model.ignoredCount) left out")

        // After a single file has been converted the list is still to be converted: new files join it.
        if let one = model.inputs.last?.url {
            model.convert(only: one)
            await wait(60) { !model.isRunning && model.summary != nil }
            check(model.summary?.converted == 1 && !model.convertedWholeList, "one file of the list is converted alone")
            BatchConvert.shared.show(adding: selected.filter { $0.pathExtension == "jpg" })
            await wait(10) { !model.isScanning }
            check(model.inputs.count == 3 && model.tab == .origin, "files added to an open window join its list, which is shown", "\(model.inputs.count) files")
            model.start(askingConflicts: false)
            await wait(120) { !model.isRunning && model.summary != nil }
        }

        // New files after a batch that took the whole list replace it.
        BatchConvert.shared.show(adding: selected.filter { $0.lastPathComponent == "Photo 2.jpg" })
        await wait(10) { !model.isScanning && model.inputs.count == 1 }
        check(model.inputs.map(\.url.lastPathComponent) == ["Photo 2.jpg"] && controllers().count == 1, "asked again, the same window takes the new selection alone",
              "\(model.inputs.map(\.url.lastPathComponent)), \(controllers().count) windows")

        // A quit that has something to prepare first, as the restart after a change of language,
        // goes on when the files in progress are finished. A batch already being stopped is not
        // asked about, so no question appears here.
        final class Count { var value = 0 }
        let quits = Count()
        check(BatchConvert.shared.quitsAtOnce(orAfterBatch: { quits.value += 1 }) && quits.value == 0, "with no batch running Nami can quit at once")
        model.start(askingConflicts: false)
        model.stop()
        let waits = !BatchConvert.shared.quitsAtOnce(orAfterBatch: { quits.value += 1 })
        check(waits && quits.value == 0, "with a batch being stopped the quit waits for the files in progress", "\(quits.value) calls")
        await wait(60) { quits.value == 1 }
        check(quits.value == 1 && !model.isRunning, "the quit goes on once the files in progress are finished", "\(quits.value) calls")

        // The choice that can make files disappear does not pass to the next window.
        model.recipe.output.conflictPolicy = .replace
        controller.window?.close()
        await wait(0.3)
        let saved = UserDefaults.standard.data(forKey: BatchConvert.recipeKey).flatMap { try? Recipe(jsonData: $0) }
        check(saved?.output.format == .jpegXL && saved?.output.folderPath == output.path && !BatchConvert.shared.isWindowOpen,
              "the closed conversion window leaves its recipe")
        BatchConvert.shared.show()
        let next = controllers().first
        check(next != nil && next !== controller && next?.model.recipe.output.format == .jpegXL && next?.model.inputs.isEmpty == true,
              "the next conversion window opens with that recipe and an empty list")
        check(next?.model.recipe.output.conflictPolicy == .rename, "the next conversion window replaces no file until it is told to",
              String(describing: next?.model.recipe.output.conflictPolicy))
        next?.window?.close()
        await wait(0.3)
        check(controllers().isEmpty && !BatchConvert.shared.isWindowOpen && !pane.view.window!.isMiniaturized, "the conversion window closes and Nami stays open")
        pane.collectionView.deselectAll(nil)
    }

    /// Command-comma: from the conversion window the settings open on the pane of the converter,
    /// from a browser window on the pane they had.
    private static func settingsFromTheKeyboard(_ conversion: NSWindow?, _ pane: ViewController) {
        guard let delegate = NSApp.delegate as? AppDelegate, let settings = delegate.settingsWindowController.window,
              let item = BatchConvert.everyItem(of: NSApp.mainMenu).first(where: { $0.action == #selector(AppDelegate.settingsMenuItemActionHandler(_:)) })
        else { return check(false, "settings: the menu item and the window are there") }
        settings.alphaValue = 0
        settings.ignoresMouseEvents = true
        func shownPane() -> String { settings.toolbar?.selectedItemIdentifier?.rawValue ?? "none" }
        check(item.keyEquivalent == "," && item.keyEquivalentModifierMask == [.command], "settings: Command-comma is on the menu item")
        delegate.settingsWindowController.open(pane: .general)
        settings.orderOut(nil)
        withKeyWindow(conversion) {
            check(delegate.validateMenuItem(item), "settings: the menu item works from the conversion window")
            delegate.settingsMenuItemActionHandler(item)
        }
        check(settings.isVisible && shownPane() == "converter", "settings: from the conversion window they open on its pane", shownPane())
        delegate.settingsWindowController.open(pane: .actions)
        settings.orderOut(nil)
        withKeyWindow(pane.view.window) { delegate.settingsMenuItemActionHandler(item) }
        check(settings.isVisible && shownPane() == "actions", "settings: from a browser window they open on the pane they had", shownPane())
        settings.orderOut(nil)
    }

    // MARK: Conversion window, on request

    /// A picture of a view, on the background of a window.
    private static func save(_ view: NSView?, as name: String, in directory: URL) {
        guard let view = view else { return check(false, "picture \(name)") }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return check(false, "picture \(name)") }
        view.cacheDisplay(in: view.bounds, to: rep)
        let image = NSImage(size: view.bounds.size, flipped: false) { rect in
            view.effectiveAppearance.performAsCurrentDrawingAppearance {
                NSColor.windowBackgroundColor.setFill()
                rect.fill()
            }
            rep.draw(in: rect)
            return true
        }
        let png = image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?.representation(using: .png, properties: [:])
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        check((try? png?.write(to: directory.appendingPathComponent(name + ".png"))) != nil, "picture \(name)")
    }

    /// Answers the modal question that `ask` shows, by the title of a button. The texts of the
    /// question are noted. It is on screen for an instant.
    private static func answering<T>(_ button: String, _ ask: () -> T) -> T {
        let timer = Timer(timeInterval: 0.05, repeats: true) { _ in
            guard let window = NSApp.modalWindow else { return }
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            press(button, in: window)
        }
        RunLoop.main.add(timer, forMode: .modalPanel)
        defer { timer.invalidate() }
        return ask()
    }

    private static func press(_ title: String, in window: NSWindow) {
        func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
        let all = window.contentView.map(views) ?? []
        let texts = all.compactMap { ($0 as? NSTextField)?.stringValue }.filter { !$0.isEmpty }
        let buttons = all.compactMap { $0 as? NSButton }.filter { !$0.title.isEmpty }
        note("        question: \(texts.joined(separator: " / ")) [\(buttons.map(\.title).joined(separator: ", "))]")
        buttons.first { $0.title == title }?.performClick(nil)
    }

    /// The questions asked while a batch is running, and pictures of the window and of the About tab.
    private static func conversionWindow(_ pane: ViewController, picturesIn directory: URL) async {
        let kept = UserDefaults.standard.data(forKey: BatchConvert.recipeKey)
        defer { UserDefaults.standard.set(kept, forKey: BatchConvert.recipeKey) }
        var recipe = Recipe(actions: [ActionStep(.grayscale), ActionStep(.text), ActionStep(.watermark)],
                            resize: ActionStep(.resize, params: ["mode": .text("longestSide"), "width": .number(9000)]))
        recipe.output.format = .webp
        recipe.output.folderPath = folder.deletingLastPathComponent().appendingPathComponent("converted").path
        UserDefaults.standard.set(try? recipe.jsonData(), forKey: BatchConvert.recipeKey)
        let photos = names(pane).filter { $0.hasPrefix("Photo") || $0.hasPrefix("Large") }.map { folder.appendingPathComponent($0) }
        func openWindow() async -> NamiConvertWindowController? {
            BatchConvert.shared.show(adding: photos)
            let found = NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? NamiConvertWindowController }.first
            await wait(10) { found?.model.isScanning == false && found?.model.inputs.isEmpty == false }
            return found
        }
        guard let controller = await openWindow() else { return check(false, "the conversion window opens") }
        let model = controller.model, content = controller.window?.contentView
        // Drawn outside the screen, the colors of the two themes mix: the light one is asked for. The
        // window has the size of a common screen, whatever the screen of this Mac.
        controller.window?.appearance = NSAppearance(named: .aqua)
        controller.window?.setFrame(NSRect(x: 0, y: 0, width: 1440, height: 900), display: true)

        await wait(1.5)
        save(content, as: "1 options", in: directory)
        model.openFolder = { _ in }
        model.tab = .origin
        await wait(0.6)
        save(content, as: "1 origin", in: directory)
        model.tab = .destination
        await wait(1.5)
        save(content, as: "1 destination", in: directory)
        model.tab = .options
        model.panel = .actions
        for (i, step) in model.recipe.actions.enumerated() {
            model.selectStep(step.id)
            await wait(0.6)
            save(content, as: "2 actions \(i + 1) \(step.kind.rawValue)", in: directory)
        }
        model.panel = .resize
        await wait(0.6)
        save(content, as: "2 resize", in: directory)
        model.panel = .watermark
        await wait(0.6)
        save(content, as: "2 watermark", in: directory)
        model.panel = .actions
        for format in OutputFormat.allCases {
            model.recipe.output.format = format
            await wait(0.4)
            save(content, as: "3 options \(format.rawValue)", in: directory)
        }
        let about = AboutSettingsViewController()
        about.view.layoutSubtreeIfNeeded()
        about.view.setFrameSize(about.preferredContentSize == .zero ? about.view.fittingSize : about.preferredContentSize)
        let aboutWindow = NSWindow(contentViewController: about)
        aboutWindow.appearance = NSAppearance(named: .aqua)
        save(about.view, as: "4 about", in: directory)

        // A batch long enough to be asked about: the watermark has no file, so it goes.
        model.recipe.actions.removeLast()
        model.recipe.output.format = .webp
        model.tab = .origin
        let stopAndQuit = NSLocalizedString("Stop and Quit", comment: ""), keep = NSLocalizedString("Keep Converting", comment: "")
        model.start(askingConflicts: false)
        await wait(1.5)
        save(content, as: "5 running", in: directory)
        let reply = answering(keep) { BatchConvert.shared.shouldTerminate() }
        check(reply == .terminateCancel && model.isRunning && !model.isStopping, "Quit, then Keep Converting: the batch goes on")

        let texts = Bundle.main.url(forResource: "NamiConvert_NamiConvertUI", withExtension: "bundle").flatMap { Bundle(url: $0) }
        func text(_ key: String) -> String { texts?.localizedString(forKey: key, value: nil, table: nil) ?? key }
        controller.window?.performClose(nil)
        await wait(3) { controller.window?.attachedSheet != nil }
        if let sheet = controller.window?.attachedSheet { press(text("close.continue"), in: sheet) }
        await wait(3) { controller.window?.attachedSheet == nil }
        check(model.isRunning && !model.isStopping && BatchConvert.shared.isWindowOpen, "close, then continue: the batch goes on")
        controller.window?.performClose(nil)
        await wait(3) { controller.window?.attachedSheet != nil }
        if let sheet = controller.window?.attachedSheet { press(text("close.stop"), in: sheet) }
        await wait(3) { !BatchConvert.shared.isWindowOpen }
        check(!BatchConvert.shared.isWindowOpen, "close, then stop: the window closes")
        await wait(60) { !model.isRunning }
        check(!model.isRunning && model.summary?.cancelled == true && (model.summary?.converted ?? 0) > 0, "the files in progress are finished", "\(String(describing: model.summary?.converted)) converted")

        // The restart after a change of language asks the same question.
        guard let again = await openWindow() else { return check(false, "the conversion window opens again") }
        again.model.openFolder = { _ in }
        again.model.start(askingConflicts: false)
        await wait(0.5)
        var restarted = false
        let atOnce = answering(stopAndQuit) { BatchConvert.shared.quitsAtOnce(orAfterBatch: { restarted = true }) }
        check(!atOnce && !restarted && again.model.isStopping, "a restart, then Stop and Quit: it waits for the files in progress")
        await wait(60) { restarted }
        check(restarted && !again.model.isRunning, "the restart goes on after them")
        save(again.window?.contentView, as: "6 stopped", in: directory)
        again.window?.close()
        await wait(0.3)
    }

    /// Command-Return opens the selected file and closes it, whatever Return is set to do.
    private static func commandReturn(_ pane: ViewController) async {
        let kept = globalVar.isEnterKeyToOpen
        defer { globalVar.isEnterKeyToOpen = kept }
        let window = pane.view.window
        func press(_ code: UInt16 = 36, _ characters: String = "\r") -> Bool {
            key(code, characters, .command, in: window).map { pane.KeyShortcutManager(event: $0) == nil } ?? false
        }
        for (name, opens) in [("Photo 2.jpg", false), ("Photo 2.jpg", true), ("Clip.mp4", false)] {
            globalVar.isEnterKeyToOpen = opens
            let event = "Command-Return, Return set to \(opens ? "Open/Close" : "Rename"), \(name)"
            guard let place = names(pane).firstIndex(of: name) else { check(false, event, "not listed"); continue }
            pane.collectionView.selectionIndexPaths = [IndexPath(item: place, section: 0)]
            window?.makeFirstResponder(pane.collectionView)
            await wait(0.4)
            let isOpening = press()
            await wait(3) { shown(pane) == name }
            check(isOpening && shown(pane) == name, "\(event): opens", shown(pane))
            await wait(0.8)
            // The Enter key of the keypad does the same
            let isClosing = press(76, "\u{3}")
            await wait(3) { pane.largeImageView.isHidden }
            check(isClosing && pane.largeImageView.isHidden, "\(event): closes", shown(pane))
            await wait(0.6)
        }
        pane.collectionView.deselectAll(nil)
    }

    private static func photo(_ pane: ViewController) async {
        await open("Photo 3.jpg", in: pane)
        pane.largeImageView.actRotateR()
        await wait(0.8)
        pane.largeImageView.actMirrorH()
        for _ in 1...2 { pane.largeImageView.zoom(direction: 1) }
        await wait(1)
        var before = look(pane)
        put("Photo 1.jpg", as: "Aaa 000.jpg")
        await listing(pane, has: "Aaa 000.jpg")
        checkUnchanged(before, pane, "a file arrives before the photo")
        pane.largeImageView.zoom(direction: 1)
        await wait(0.8)
        before = look(pane)
        remove("Aaa 000.jpg")
        await listing(pane, lacks: "Aaa 000.jpg")
        checkUnchanged(before, pane, "a file before the photo goes away")
        pane.nextLargeImage()
        await wait(1)
        check(shown(pane) == "Photo 4.jpg" && look(pane).rotation == 0 && !look(pane).isMirrored, "the next photo is straight", shown(pane))
        pane.previousLargeImage()
        await wait(1)
        check(shown(pane) == "Photo 3.jpg" && look(pane).rotation == 0, "back to a straight photo", shown(pane))
    }

    private static func savedAgain(_ pane: ViewController) async {
        pane.largeImageView.zoom(direction: 1)
        await wait(0.8)
        put("Photo 5.jpg", as: "Photo 3.jpg")
        await wait(2.2)
        check(shown(pane) == "Photo 3.jpg" && abs(ratio(look(pane).size) - 1500.0 / 846) < 0.02, "a photo saved again is loaded again", "\(look(pane).size)")
        check(pane.currLargeImagePos == names(pane).firstIndex(of: "Photo 3.jpg"), "a photo saved again keeps its place")
        pane.refreshAll([.all], needLoadThumbPriority: true)
        await wait(2.2)
        check(shown(pane) == "Photo 3.jpg" && look(pane).size.width > 100, "every thumbnail made again: the photo is there", "\(look(pane).size)")
    }

    /// The folder is read again while a photo is still loading, and its place in the list changes.
    private static func stillLoading(_ pane: ViewController) async {
        await open("Large 1.jpg", in: pane)
        let slots = pane.largeImageLoadSlots
        for isArriving in [true, false] {
            pane.nextLargeImage()
            await wait(1.2)
            let whole = look(pane).size
            pane.previousLargeImage()
            await wait(1.2)
            LargeImageProcessor.clearCache()
            Thread.detachNewThread { slots.wait(); slots.wait(); Thread.sleep(forTimeInterval: 2.2); slots.signal(); slots.signal() }
            await wait(0.1)
            pane.nextLargeImage()
            let name = shown(pane), event = "a file \(isArriving ? "arrives" : "goes away") while a photo is loading"
            await wait(0.2)
            check(pane.largeImageView.imageView.image === pane.largeImageView.file.image, "\(event): first its thumbnail")
            if isArriving { put("Photo 1.jpg", as: "Aaa 000.jpg") } else { remove("Aaa 000.jpg") }
            await wait(4.2)
            check(shown(pane) == name, "\(event): same file", shown(pane))
            check(look(pane).size == whole && pane.largeImageView.imageView.image !== pane.largeImageView.file.image, "\(event): then the photo itself", "\(look(pane).size)")
            check(pane.currLargeImagePos == names(pane).firstIndex(of: name), "\(event): right place in the list")
        }
    }

    /// The three devices over a photo, with the options of the mouse off and on: the events take
    /// the same two steps as in the window. What NamiDbg had chosen is put back.
    private static func scrolls(_ pane: ViewController) async {
        let reversed = [true, false].map { MouseOptions.reverseKey(wheelThatBrowses: $0) }
            + [MagicMouseUse.zoom, .sideways, .upAndDown].flatMap { use in [MouseOptions.Axis.sideways, .upAndDown].map { MouseOptions.reverseKey(magicMouse: use, $0) } }
        let keys = [MouseOptions.wheelKey, MouseOptions.magicMouseKey, MouseOptions.magicMouseAxisKey, TrackpadOptions.defaultsKey,
                    ViewerOptions.pausesAtFitKey, ViewerOptions.pausesAtActualSizeKey] + reversed
        let defaults = UserDefaults.standard, kept = keys.map { defaults.object(forKey: $0) }
        defer { for (key, value) in zip(keys, kept) { value == nil ? defaults.removeObject(forKey: key) : defaults.set(value, forKey: key) } }
        keys.forEach(defaults.removeObject)
        check(!MouseOptions.wheelChangesImage && MouseOptions.magicMouseUse == .zoom && MouseOptions.magicMouseAxis == .sideways, "scrolls: before any choice both mice zoom")
        check(ViewerOptions.pausesAtFit && ViewerOptions.pausesAtActualSize && !reversed.contains(where: MouseOptions.isReversed), "scrolls: before any choice the zoom pauses twice and no direction is reversed")
        TrackpadOptions.twoFingersChangeImage = false
        ViewerOptions.pausesAtFit = false
        ViewerOptions.pausesAtActualSize = false

        enum Device { case trackpad, magicMouse, wheel }
        func send(_ device: Device, x: Int32, y: Int32, phase: Int64 = 0, flags: CGEventFlags = []) {
            guard let source = CGEvent(scrollWheelEvent2Source: nil, units: device == .wheel ? .line : .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0) else { return }
            source.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
            source.flags = flags
            guard let event = NSEvent(cgEvent: source) else { return }
            TrackpadFingers.now.read(count: device == .trackpad ? 2 : 0, at: event.timestamp)
            pane.handleScrollWheel(event)
            pane.largeImageView.scrollWheel(with: event)
        }
        /// A finger that moves by eight times this much: began, changed, ended.
        func stroke(_ device: Device, x: Int32 = 0, y: Int32 = 0, flags: CGEventFlags = []) {
            send(device, x: x, y: y, phase: 1, flags: flags)
            for _ in 1...7 { send(device, x: x, y: y, phase: 2, flags: flags) }
            send(device, x: 0, y: 0, phase: 4, flags: flags)
        }
        /// The photo in the middle, this many times as large as the view.
        func put(_ times: CGFloat) -> CGRect {
            let view = pane.largeImageView.bounds.size, picture = pane.largeImageView.imageView!
            picture.frame = CGRect(x: view.width * (1 - times) / 2, y: view.height * (1 - times) / 2, width: view.width * times, height: view.height * times)
            return picture.frame
        }
        func frame() -> CGRect { pane.largeImageView.imageView.frame }
        func percent() -> CGFloat { frame().width / pane.largeImageView.customZoomSize().width * 100 }
        /// The photo comes back after a check that changed it, and the wheel is at rest.
        func again() async {
            await wait(0.9)
            if shown(pane) != "Large 2.jpg" { await open("Large 2.jpg", in: pane) }
        }

        await open("Large 2.jpg", in: pane)
        // The view of the photo is the one under the pointer: the touches it gets go up to the large view
        let large = pane.largeImageView!, middle = large.superview?.convert(CGPoint(x: large.bounds.midX, y: large.bounds.midY), from: large) ?? .zero
        let under = large.hitTest(middle)
        check(under === large || under === large.imageView, "scrolls: the photo is the view under the pointer", "\(under.map { String(describing: type(of: $0)) } ?? "nothing")")
        check([large, large.imageView].allSatisfy { $0.allowedTouchTypes.contains(.indirect) }, "scrolls: the photo and the large view take the touches of the trackpad")
        var before = put(2)
        stroke(.trackpad, y: 12)
        check(frame().size == before.size && frame().minY < before.minY, "scrolls: two fingers on the trackpad move a larger photo", "\(before) to \(frame())")
        before = put(0.5)
        stroke(.trackpad, y: 12)
        stroke(.trackpad, x: 12)
        check(frame() == before && shown(pane) == "Large 2.jpg", "scrolls: on a photo in view they do nothing", "\(shown(pane)), \(before) to \(frame())")

        for times in [0.5, 2] as [CGFloat] {
            before = put(times)
            stroke(.magicMouse, y: 5)
            let up = frame()
            check(up.width > before.width && up.width < before.width * 1.2 && shown(pane) == "Large 2.jpg", "scrolls: the Magic Mouse zooms in, photo at \(times) of the view", "\(before.width) to \(up.width)")
            stroke(.magicMouse, y: -5)
            check(frame().width < up.width, "scrolls: and out", "\(up.width) to \(frame().width)")
            before = frame()
            stroke(.magicMouse, x: 12)
            check(frame() == before && shown(pane) == "Large 2.jpg", "scrolls: sideways nothing")
        }

        before = put(0.5)
        send(.wheel, x: 0, y: 1)
        let first = percent()
        send(.wheel, x: 0, y: 4)
        let second = percent()
        check(frame().width > before.width && [first, second].allSatisfy { value in ZoomSteps.stops.contains { abs($0 - value) < 1e-6 } } && second > first,
              "scrolls: each click of the wheel is a step, on round percentages", "\(first), \(second)")
        send(.wheel, x: 0, y: -1)
        check(abs(percent() - first) < 1e-6, "scrolls: a click back, the step before", "\(percent())")
        await again()
        check(abs(percent() - first) < 1e-6 && shown(pane) == "Large 2.jpg", "scrolls: the photo drawn again keeps that zoom", "\(percent())")

        MouseOptions.wheelChangesImage = true
        before = put(2)
        send(.wheel, x: 0, y: -3)
        check(frame().size == before.size && frame().minY > before.minY && shown(pane) == "Large 2.jpg", "scrolls, wheel that changes image: it moves a larger photo", "\(before) to \(frame())")
        for (name, flags) in [("Command", CGEventFlags.maskCommand), ("Shift", .maskShift)] {
            before = put(2)
            send(.wheel, x: 0, y: -1, flags: flags)
            check(frame().width < before.width && shown(pane) == "Large 2.jpg", "scrolls, wheel that changes image: with \(name) it zooms", "\(before.width) to \(frame().width)")
        }
        // macOS turns a wheel sideways while Shift is down
        before = put(2)
        send(.wheel, x: 1, y: 0, flags: .maskShift)
        check(frame().width > before.width && shown(pane) == "Large 2.jpg", "scrolls, wheel that changes image: with Shift a sideways turn zooms too", "\(before.width) to \(frame().width)")
        await again()
        _ = put(0.5)
        send(.wheel, x: 0, y: -1)
        check(shown(pane) == "Large 3.jpg", "scrolls, wheel that changes image: a click goes to the next photo", shown(pane))
        await again()
        _ = put(0.5)
        send(.wheel, x: 0, y: 1)
        check(shown(pane) == "Large 1.jpg", "scrolls, wheel that changes image: a click back goes to the previous one", shown(pane))
        await again()
        defaults.set(true, forKey: MouseOptions.reverseKey(wheelThatBrowses: true))
        _ = put(0.5)
        send(.wheel, x: 0, y: 1)
        check(shown(pane) == "Large 3.jpg", "scrolls, reversed wheel that changes image: the other way round", shown(pane))
        MouseOptions.wheelChangesImage = false
        await again()
        before = put(0.5)
        send(.wheel, x: 0, y: 1)
        check(frame().width > before.width, "scrolls: the wheel that zooms has its own direction")
        defaults.set(true, forKey: MouseOptions.reverseKey(wheelThatBrowses: false))
        before = put(0.5)
        send(.wheel, x: 0, y: 1)
        check(frame().width < before.width, "scrolls: reversed, it zooms the other way round")

        await again()
        MouseOptions.magicMouseChangesImage = true
        before = put(0.5)
        stroke(.magicMouse, y: 5)
        check(frame().width > before.width && shown(pane) == "Large 2.jpg", "scrolls, Magic Mouse with left and right: up and down zoom")
        await again()
        stroke(.magicMouse, x: -12)
        check(shown(pane) == "Large 3.jpg", "scrolls, Magic Mouse with left and right: one photo for each stroke", shown(pane))
        await again()
        MouseOptions.magicMouseAxis = .upAndDown
        before = put(2)
        stroke(.magicMouse, y: 12)
        check(frame().size == before.size && frame().minY < before.minY && shown(pane) == "Large 2.jpg", "scrolls, Magic Mouse with up and down: it moves a larger photo", "\(before) to \(frame())")
        _ = put(0.5)
        stroke(.magicMouse, y: 12)
        check(shown(pane) == "Large 1.jpg", "scrolls, Magic Mouse with up and down: one photo for each stroke", shown(pane))
        await again()
        before = put(2)
        stroke(.magicMouse, y: 5, flags: .maskShift)
        check(frame().width > before.width && shown(pane) == "Large 2.jpg", "scrolls, Magic Mouse with up and down: with Shift it zooms", "\(before.width) to \(frame().width)")
        await again()
        defaults.set(true, forKey: MouseOptions.reverseKey(magicMouse: .upAndDown, .upAndDown))
        _ = put(0.5)
        stroke(.magicMouse, y: 12)
        check(shown(pane) == "Large 3.jpg", "scrolls, reversed Magic Mouse with up and down: the other way round", shown(pane))
        MouseOptions.magicMouseChangesImage = false
        await again()
        before = put(0.5)
        stroke(.magicMouse, y: 5)
        check(frame().width > before.width, "scrolls: the Magic Mouse that zooms has its own direction")

        // The pauses: the zoom stops there for a while, then goes on
        ViewerOptions.pausesAtFit = true
        await again()
        let fit = large.zoomRests.fit ?? 0
        let size = CGSize(width: large.customZoomSize().width * fit, height: large.customZoomSize().height * fit)
        check(fit > 0 && size.width <= large.bounds.width + 1 && size.height <= large.bounds.height + 1
              && (abs(size.width - large.bounds.width) < 1 || abs(size.height - large.bounds.height) < 1), "pauses: the fitted size is known", "\(fit), \(size) in \(large.bounds.size)")
        /// The photo a little smaller than when it fits, in the middle.
        func almostFitted() {
            large.imageView.frame = CGRect(x: 0, y: 0, width: large.bounds.width, height: large.bounds.height).insetBy(dx: (large.bounds.width - size.width * 0.97) / 2, dy: (large.bounds.height - size.height * 0.97) / 2)
        }
        almostFitted()
        stroke(.magicMouse, y: 5)
        check(abs(frame().width - size.width) < 0.5, "pauses: the Magic Mouse stops at the fitted size", "\(frame().width), fitted \(size.width)")
        for _ in 1...6 { stroke(.magicMouse, y: 5) }
        check(frame().width > size.width + 1, "pauses: then it goes on", "\(frame().width), fitted \(size.width)")
        almostFitted()
        send(.wheel, x: 0, y: -1)
        check(abs(frame().width - size.width) < 0.5, "pauses: a click of the wheel stops there too", "\(frame().width), fitted \(size.width)")
        ViewerOptions.pausesAtFit = false
        almostFitted()
        stroke(.magicMouse, y: 5)
        check(frame().width > size.width + 1, "pauses: with the option off it doesn't stop", "\(frame().width), fitted \(size.width)")
        await wait(1)
    }

    private static func video(_ pane: ViewController) async {
        await open("Clip.mp4", in: pane)
        await wait(0.8)
        let player = pane.largeImageView.queuePlayer, item = player?.currentItem
        let first = player?.currentTime().seconds ?? -1, asked = Date()
        put("Photo 1.jpg", as: "Aaa 000.jpg")
        await wait(2)
        let passed = Date().timeIntervalSince(asked), last = pane.largeImageView.queuePlayer?.currentTime().seconds ?? -1
        check(names(pane).contains("Aaa 000.jpg") && shown(pane) == "Clip.mp4", "a file arrives during a video: same file", shown(pane))
        check(player === pane.largeImageView.queuePlayer && item === pane.largeImageView.queuePlayer?.currentItem && abs(last - first - passed) < 0.5,
              "a file arrives during a video: it goes on playing", String(format: "from %.2f to %.2f in %.2f s", first, last, passed))
        check(pane.currLargeImagePos == names(pane).firstIndex(of: "Clip.mp4"), "a file arrives during a video: right place in the list")
        remove("Aaa 000.jpg")
        await listing(pane, lacks: "Aaa 000.jpg")
    }

    /// A video that macOS does not open: its picture and its size come from the FFmpeg inside the app.
    private static func otherVideo() {
        let url = URL(fileURLWithPath: environment["NAMI_CHECKS_VIDEO"] ?? "/tmp/none.webm")
        let picture = getVideoThumbnailFFmpeg(for: url), size = getVideoResolutionFFmpeg(for: url)
        check(FFmpegKitWrapper.shared.getIfLoaded() && picture != nil && size == NSSize(width: 160, height: 96),
              "the FFmpeg inside the app draws and measures a WebM", "\(picture?.size ?? .zero), \(size ?? .zero)")
    }

    private static func vector(_ pane: ViewController) async {
        let name = "Drawing.svg"
        await open(name, in: pane)
        for _ in 1...3 { pane.largeImageView.zoom(direction: 1) }
        await wait(1)
        let before = look(pane)
        put("Photo 1.jpg", as: "Aaa 000.jpg")
        await listing(pane, has: "Aaa 000.jpg")
        checkUnchanged(before, pane, "a file arrives before a zoomed SVG")
        check(pane.largeImageView.imageView.isShowingSVG, "the SVG is still drawn as such")
        pane.refreshAll([.all], needLoadThumbPriority: true)
        await wait(2.2)
        check(shown(pane) == name && pane.largeImageView.imageView.isShowingSVG, "every thumbnail made again: the SVG is there", shown(pane))
    }

    private static func deleted(_ pane: ViewController) async {
        await open("Photo 4.jpg", in: pane)
        remove("Photo 4.jpg")
        await listing(pane, lacks: "Photo 4.jpg")
        check(["Photo 3.jpg", "Photo 5.jpg"].contains(shown(pane)), "the photo shown is deleted: the one next to it", shown(pane))
        check(pane.currLargeImagePos == names(pane).firstIndex(of: shown(pane)), "the photo shown is deleted: right place in the list")
    }

    /// Files deleted by Nami itself leave the list at once, without the folder being read again: a
    /// file that arrives in the meantime unannounced is not there yet. Nothing goes to the trash:
    /// the files are samples, removed here, and Nami is told that it did it.
    private static func trashed(_ pane: ViewController) async {
        func delete(_ gone: [String]) {
            let urls = gone.map { folder.appendingPathComponent($0) }
            pane.publicVar.isInFileOperation = true
            gone.forEach { remove($0) }
            pane.fileDB.lock()
            let current = pane.fileDB.curFolder
            pane.fileDB.unlock()
            pane.finishDelete(of: urls, errors: [:], commonError: nil, curFolder: current)
        }
        for number in 1...5 { put("Photo \(number % 2 + 1).jpg", as: "Zz \(number).jpg") }
        await listing(pane, has: "Zz 5.jpg")
        await wait(1)

        await open("Zz 3.jpg", in: pane)
        let before = names(pane)
        delete(["Zz 3.jpg"])
        check(names(pane) == before.filter { $0 != "Zz 3.jpg" }, "the photo shown is deleted from Nami: off the list at once", names(pane).joined(separator: ", "))
        await wait(1)
        check(["Zz 2.jpg", "Zz 4.jpg"].contains(shown(pane)), "the photo shown is deleted from Nami: the one next to it", shown(pane))
        check(pane.currLargeImagePos == names(pane).firstIndex(of: shown(pane)), "the photo shown is deleted from Nami: right place in the list")

        pane.closeLargeImage(0)
        await wait(3) { pane.largeImageView.isHidden }
        await wait(0.5)
        let kept = names(pane).filter { !["Zz 1.jpg", "Zz 5.jpg"].contains($0) }
        delete(["Zz 1.jpg", "Zz 5.jpg"])
        check(names(pane) == kept, "two photos deleted in the grid: off the list at once", names(pane).joined(separator: ", "))
        await wait(1)
        check(names(pane) == kept && pane.collectionView.numberOfItems(inSection: 0) == kept.count, "two photos deleted in the grid: as many places as files",
              "\(pane.collectionView.numberOfItems(inSection: 0)) for \(kept.count)")
        await open("Zz 4.jpg", in: pane)
        check(shown(pane) == "Zz 4.jpg", "after a deletion the photo opened is the one asked for", shown(pane))
        pane.closeLargeImage(0)
        await wait(3) { pane.largeImageView.isHidden }

        // One that is still there: the folder is read again
        pane.fileDB.lock()
        let current = pane.fileDB.curFolder
        pane.fileDB.unlock()
        remove("Zz 2.jpg")
        pane.finishDelete(of: [folder.appendingPathComponent("Zz 2.jpg"), folder.appendingPathComponent("Zz 4.jpg")], errors: [:],
                          commonError: CancellationError(), curFolder: current)
        await listing(pane, lacks: "Zz 2.jpg")
        check(names(pane).contains("Zz 4.jpg"), "a deletion that leaves one file: the other stays listed")
        delete(["Zz 4.jpg"])
        await wait(0.5)

        for sound in [FileOperationSound.transfer, .trash] {
            check(FileManager.default.fileExists(atPath: sound.url.path), "the sound of the Finder is where Nami looks for it", sound.url.path)
        }
    }

    /// The folders open in the sidebar open again after a relaunch.
    private static func sidebar(_ pane: ViewController) async {
        let key = "dirTreeExpandedItems"
        let kept = UserDefaults.standard.object(forKey: key), follows = globalVar.dirTreeAutoExpand
        defer {
            globalVar.dirTreeAutoExpand = follows
            UserDefaults.standard.set(kept, forKey: key)
        }
        guard let tree = pane.outlineView else { return check(false, "the sidebar is there") }
        globalVar.dirTreeAutoExpand = false
        func opened() -> [String] {
            (0..<tree.numberOfRows).compactMap { tree.item(atRow: $0) as? TreeNode }.filter { tree.isItemExpanded($0) }.map(\.fullPath)
        }
        opened().reversed().forEach { path in
            if let row = (0..<tree.numberOfRows).first(where: { (tree.item(atRow: $0) as? TreeNode)?.fullPath == path }) { tree.collapseItem(tree.item(atRow: row)) }
        }
        check(UserDefaults.standard.stringArray(forKey: key) == [], "sidebar: closed folders are saved as closed", "\(UserDefaults.standard.stringArray(forKey: key) ?? [])")
        guard let row = (0..<tree.numberOfRows).first(where: { tree.isExpandable(tree.item(atRow: $0)) }), let node = tree.item(atRow: row) as? TreeNode else {
            return check(false, "sidebar: a folder to open")
        }
        tree.expandItem(node)
        await wait(0.3)
        check(UserDefaults.standard.stringArray(forKey: key) == [node.fullPath], "sidebar: an open folder is saved", "\(UserDefaults.standard.stringArray(forKey: key) ?? [])")
        tree.reloadData()
        globalVar.dirTreeAutoExpand = true
        opened().isEmpty ? () : tree.collapseItem(nil, collapseChildren: true)
        globalVar.dirTreeAutoExpand = false
        pane.outlineViewManager.restoreExpandedItems()
        check(opened() == [node.fullPath], "sidebar: the folder is open again", "\(opened())")
    }

    private static func onlyOne(_ pane: ViewController) async {
        pane.closeLargeImage(0)
        await wait(3) { pane.largeImageView.isHidden }
        await wait(0.4)
        let single = folder.appendingPathComponent("Single", isDirectory: true)
        try? FileManager.default.createDirectory(at: single, withIntermediateDirectories: true)
        put("Photo 1.jpg", as: "Only.jpg", in: single)
        pane.switchDirByDirection(direction: .zero, dest: single.absoluteString, stackDeep: 0)
        await wait(6) { names(pane) == ["Only.jpg"] }
        await wait(1)
        await open("Only.jpg", in: pane)
        pane.largeImageView.zoom(direction: 1)
        await wait(0.6)
        let before = look(pane)
        pane.scheduledRefresh()
        await wait(1.5)
        checkUnchanged(before, pane, "a folder with one photo is read again")
        put("Photo 5.jpg", as: "Only.jpg", in: single)
        await wait(2.4)
        check(abs(ratio(look(pane).size) - 1500.0 / 846) < 0.02, "the only photo of a folder, saved again, is loaded again", "\(look(pane).size)")
    }
}
