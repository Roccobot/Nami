import AppKit
import XCTest
import NamiConvertCore
@testable import NamiAnnotateCore
@testable import NamiAnnotateUI

/// A window that is never on the screen, on a picture made here, with preferences of its own.
final class Studio {
    let folder: URL
    let photo: URL
    let controller: AnnotateWindowController
    let defaults: UserDefaults
    private let suite = "NamiAnnotateUITests.\(UUID().uuidString)"

    var session: AnnotateSession { controller.session }
    var editor: Editor { session.editor! }
    var stage: StageView { controller.model.stage }
    var window: NSWindow { controller.window! }

    init(size: CGSize = CGSize(width: 1_440, height: 900), pixels: (Int, Int) = (3_000, 2_000), name: String = "Vela al tramonto.png", isOpaque: Bool = false) throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("NamiAnnotateUI-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        photo = folder.appendingPathComponent(name)
        try Editor.png(Self.picture(pixels.0, pixels.1, isOpaque: isOpaque))!.write(to: photo)
        defaults = UserDefaults(suiteName: suite)!
        OwnInk.shared.defaults = defaults
        let session = AnnotateSession(url: photo, converter: NamiConverter(), general: { GeneralSettings() }, defaults: defaults)
        controller = AnnotateWindowController(session: session)
        window.setFrame(CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size), display: false)
        session.open()
        wait { session.state != .opening }
        settle()
    }

    deinit {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Lets the main thread work until something holds.
    func wait(_ seconds: TimeInterval = 120, until isTrue: () -> Bool) {
        let end = Date().addingTimeInterval(seconds)
        while !isTrue(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        XCTAssertTrue(isTrue(), "it took too long")
    }

    func settle() {
        for _ in 0..<3 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            window.contentView?.layoutSubtreeIfNeeded()
        }
    }

    static func picture(_ width: Int, _ height: Int, isOpaque: Bool = false) -> CGImage {
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: Ink.space,
                          bitmapInfo: (isOpaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast).rawValue)!
        let w = CGFloat(width), h = CGFloat(height)
        let colors = [Ink(0x143647), Ink(0x28506B), Ink(0xF0C08A), Ink(0x6F8D92), Ink(0x8FB0BE)].map { $0.color() }
        let gradient = CGGradient(colorsSpace: Ink.space, colors: colors as CFArray, locations: [0, 0.42, 0.44, 0.7, 1])!
        c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        c.setFillColor(Ink(0xF4EAD9).color())
        c.move(to: CGPoint(x: w * 0.5, y: h * 0.42)); c.addLine(to: CGPoint(x: w * 0.5, y: h * 0.8)); c.addLine(to: CGPoint(x: w * 0.62, y: h * 0.42)); c.fillPath()
        c.setFillColor(Ink(0x3A2A22).color())
        c.fill(CGRect(x: w * 0.44, y: h * 0.38, width: w * 0.2, height: h * 0.03))
        return c.makeImage()!
    }

    // MARK: Pointer and keys

    private func mouse(_ type: NSEvent.EventType, _ u: CGPoint, _ keys: NSEvent.ModifierFlags, _ clicks: Int) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: stage.convert(stage.point(u), to: nil), modifierFlags: keys, timestamp: 0,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
    }

    /// On the screen, where the controls of macOS follow the pointer, and transparent.
    func showUnseen() {
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderFrontRegardless()
        settle()
    }

    func every<V: NSView>(_ kind: V.Type) -> [V] {
        func all(_ view: NSView) -> [V] { (view as? V).map { [$0] } ?? view.subviews.flatMap(all) }
        return window.contentView.map(all) ?? []
    }

    /// The button goes down and up at a point of the window, through the queue of the events.
    func press(at place: CGPoint, clicks: Int) {
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                               context: nil, eventNumber: clicks, clickCount: clicks, pressure: type == .leftMouseDown ? 1 : 0)!
        }
        NSApp.postEvent(event(.leftMouseDown), atStart: false)
        NSApp.postEvent(event(.leftMouseUp), atStart: false)
        let end = Date().addingTimeInterval(0.5)
        while Date() < end {
            if let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.02), inMode: .default, dequeue: true) { window.sendEvent(next) }
        }
        settle()
    }

    /// With `isHeld` the button stays down.
    func drag(_ a: CGPoint, _ b: CGPoint, _ keys: NSEvent.ModifierFlags = [], isHeld: Bool = false) {
        stage.mouseDown(with: mouse(.leftMouseDown, a, keys, 1))
        for i in 1...8 {
            let t = CGFloat(i) / 8
            stage.mouseDragged(with: mouse(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), keys, 1))
        }
        if !isHeld { stage.mouseUp(with: mouse(.leftMouseUp, b, keys, 1)) }
    }

    func click(_ p: CGPoint, _ keys: NSEvent.ModifierFlags = [], times: Int = 1) {
        for n in 1...times {
            stage.mouseDown(with: mouse(.leftMouseDown, p, keys, n))
            stage.mouseUp(with: mouse(.leftMouseUp, p, keys, n))
        }
    }

    @discardableResult
    func key(_ text: String, _ keys: NSEvent.ModifierFlags = [], code: UInt16 = 0) -> Bool {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: keys, timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                     characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
        return keys.contains(.command) ? controller.takes(event) : controller.takesPlain(event)
    }

    // MARK: Pictures to look at

    /// Mean difference between two images of the same size, in steps of 255.
    static func difference(_ a: CGImage, _ b: CGImage) -> Double {
        func bytes(_ i: CGImage) -> [UInt8] {
            let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: Ink.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
            return Array(UnsafeRawBufferPointer(start: c.data!, count: i.width * i.height * 4))
        }
        let p = bytes(a), q = bytes(b)
        guard p.count == q.count else { return 255 }
        return zip(p, q).reduce(0.0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(p.count)
    }

    /// What the photo and the marks look like in the window, in pixels for a point.
    func seen(_ side: CGFloat = 2) -> CGImage {
        stage.layoutSubtreeIfNeeded()
        let r = stage.imageRect, c = CGContext(data: nil, width: Int(r.width * side), height: Int(r.height * side), bitsPerComponent: 8, bytesPerRow: 0, space: Ink.space,
                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: side, y: side)
        c.translateBy(x: -r.minX, y: -r.minY)
        stage.render(in: c)
        return c.makeImage()!
    }

    /// The window as it would be seen, in the folder of `NAMI_SHOTS`.
    func keep(_ name: String, isDark: Bool = false) {
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        settle()
        guard let folder = ProcessInfo.processInfo.environment["NAMI_SHOTS"], let view = window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(rep)
        let side = 2, whole = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * side, pixelsHigh: Int(view.bounds.height) * side, bitsPerSample: 8,
                                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        whole.size = view.bounds.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: whole)
        let c = NSGraphicsContext.current!.cgContext
        image.draw(in: view.bounds)
        let place = view.convert(stage.convert(stage.bounds, to: nil), from: nil)
        let bottom = view.isFlipped ? view.bounds.height - place.maxY : place.minY
        c.saveGState()
        c.translateBy(x: place.minX, y: bottom)
        c.clip(to: stage.bounds)
        stage.render(in: c)
        c.restoreGState()
        NSGraphicsContext.restoreGraphicsState()
        try? whole.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }
}
