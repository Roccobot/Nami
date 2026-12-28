//
//  FinderPreview.swift
//  Nami
//
//  The preview of SVG files asked from the Finder. macOS draws the space bar preview of an SVG
//  with a component of its own, which no app can replace, so Nami offers a service: 'Preview in
//  Nami', in the context menu and in the Services menu of the Finder, with a keyboard shortcut
//  (NSServices in Info.plist, the title in ServicesMenu.xcstrings). The service opens a panel
//  with the drawing as the large view draws it, on the same checkerboard: the proportions of the
//  artboard, the longest side at least 640 points and at most 80% of the screen. Esc and the space
//  bar close it, the arrows go through the selected files and Return opens the file in a browser
//  window.
//

import Cocoa

/// The provider of the service, and the owner of the panel.
final class FinderPreview: NSObject {
    static let shared = FinderPreview()

    private(set) var panel: FinderPreviewPanel?
    /// The opening of the browser window, kept back while Nami waits for the request it was
    /// started for.
    private var heldLaunch: DispatchWorkItem?
    /// How long a launch waits for the request before Nami opens as usual.
    private static let launchPatience: TimeInterval = 3

    // MARK: Service

    /// The message of the service: the pasteboard holds the files selected in the Finder.
    @objc func previewInNami(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        show(Self.files(in: pasteboard))
    }

    static func files(in pasteboard: NSPasteboard) -> [URL] {
        var urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if urls.isEmpty, let paths = pasteboard.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String] {
            urls = paths.map { URL(fileURLWithPath: $0) }
        }
        return urls.filter { SVGDocument.handles($0) }
    }

    /// Shows `files` in the panel, the first one first. A panel already open takes the new files.
    func show(_ files: [URL]) {
        guard !files.isEmpty else { return }
        heldLaunch?.cancel()
        heldLaunch = nil
        let panel = self.panel ?? FinderPreviewPanel()
        self.panel = panel
        panel.show(files, on: Self.screenUnderPointer()) { panel in
            // Above the windows of the Finder even while Nami is not yet the active app
            panel.orderFrontRegardless()
            panel.makeKey()
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private static func screenUnderPointer() -> NSScreen? {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
    }

    /// The panel is the last window when Nami was started for the service: closed, it quits Nami
    /// as the last browser window does. `staysOpen` is for a panel that leaves its file to a
    /// browser window.
    @MainActor fileprivate func panelDidClose(staysOpen: Bool) {
        panel = nil
        guard !staysOpen, globalVar.windowNum == 0, globalVar.terminateAfterLastWindowClosed, !BatchConvert.shared.isWindowOpen else { return }
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }

    // MARK: Launch

    /// True when macOS started Nami to run the service: the launch event says so. The browser
    /// window then stays closed and the preview comes alone; `openAsUsual` runs if no request
    /// arrives in time.
    func holdsLaunch(openAsUsual: @escaping () -> Void) -> Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        guard event?.eventID == AEEventID(kAEOpenApplication),
              event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsServiceItem) else { return false }
        log("Started for the Finder service: the browser window waits for the request")
        let wait = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.heldLaunch = nil
            if self.panel == nil { openAsUsual() }
        }
        heldLaunch = wait
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.launchPatience, execute: wait)
        return true
    }
}

// MARK: - Panel

final class FinderPreviewPanel: NSPanel, NSWindowDelegate {
    /// The longest side of a drawing is at least this long, so that a small icon can be seen.
    static let leastSide: CGFloat = 640
    /// No side of a drawing takes more than this share of the visible area of the screen.
    static let screenShare: CGFloat = 0.8
    /// The content is never smaller than this: a very long artboard keeps a window around it.
    static let leastContent = NSSize(width: 240, height: 120)
    /// The content when a file can't be drawn.
    private static let messageContent = NSSize(width: 480, height: 200)

    private(set) var files: [URL] = []
    private(set) var index = 0
    let preview = FinderPreviewView()
    /// The screen the panel was asked on: every file is centered there.
    private var home: NSScreen?
    private var task: SVGRenderTask?
    /// Counts the files shown, so that a file that takes long does not land on the next one.
    private var serial = 0
    private var leavesFileToBrowser = false

    init() {
        super.init(contentRect: NSRect(origin: .zero, size: NSSize(width: Self.leastSide, height: Self.leastSide)),
                   styleMask: [.titled, .closable], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isFloatingPanel = false
        becomesKeyOnlyIfNeeded = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        contentView = preview
        initialFirstResponder = preview
        delegate = self
    }

    override var canBecomeKey: Bool { true }

    var file: URL? { files.indices.contains(index) ? files[index] : nil }

    /// The size of a drawing on screen: the proportions of `artboard`, its longest side the larger
    /// of `leastSide` and its own, and no side beyond `screenShare` of `visible`.
    static func drawingSize(for artboard: NSSize, in visible: NSSize) -> NSSize {
        guard artboard.width > 0, artboard.height > 0 else { return NSSize(width: leastSide, height: leastSide) }
        let longest = max(artboard.width, artboard.height)
        let scale = min(max(leastSide, longest) / longest,
                        visible.width * screenShare / artboard.width, visible.height * screenShare / artboard.height)
        return NSSize(width: max((artboard.width * scale).rounded(), 1), height: max((artboard.height * scale).rounded(), 1))
    }

    // MARK: Files

    /// Shows the first of `files` in the middle of `screen`. `reveal` runs once the panel has the
    /// size of the file, which is read off the main thread.
    func show(_ files: [URL], on screen: NSScreen?, reveal: @escaping (FinderPreviewPanel) -> Void) {
        self.files = files
        home = screen ?? self.screen ?? NSScreen.main
        show(at: 0, reveal: reveal)
    }

    private func show(at index: Int, reveal: ((FinderPreviewPanel) -> Void)? = nil) {
        guard files.indices.contains(index) else { return }
        self.index = index
        serial += 1
        let serial = self.serial, url = files[index]
        task?.cancel()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // The root tag is enough for the size, so the panel does not wait for a large file
            let size = SVGDocument.size(of: url)
            DispatchQueue.main.async {
                guard let self = self, serial == self.serial else { return }
                self.title = FileNameRules.onScreen(url.lastPathComponent)
                self.preview.setAccessibilityLabel(self.title)
                self.fit(size)
                reveal?(self)
            }
            guard size != nil else { return }
            let document = SVGDocument.load(url)
            DispatchQueue.main.async {
                guard let self = self, serial == self.serial else { return }
                guard let document = document else { return self.fit(nil) }
                if document.size != size { self.fit(document.size) }
                self.draw(document, serial: serial)
            }
        }
    }

    /// Gives the panel the size of `artboard` and centers it on its screen; nil is a file that
    /// can't be drawn.
    private func fit(_ artboard: NSSize?) {
        let visible = (home ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let drawing = artboard.map { Self.drawingSize(for: $0, in: visible.size) }
        let wanted = drawing ?? Self.messageContent
        let content = NSSize(width: max(wanted.width, Self.leastContent.width), height: max(wanted.height, Self.leastContent.height))
        var frame = frameRect(forContentRect: NSRect(origin: .zero, size: content))
        frame.origin = NSPoint(x: (visible.midX - frame.width / 2).rounded(), y: (visible.midY - frame.height / 2).rounded())
        setFrame(frame, display: true)
        preview.layOut(drawing: drawing)
    }

    private func draw(_ document: SVGDocument, serial: Int) {
        let size = preview.artboard.size
        let scale = home?.backingScaleFactor ?? backingScaleFactor
        let region = SVGRegion(fitting: document.size, length: Double(max(size.width, size.height) * scale))
        task = SVGRenderer.render(document, region, priority: .large) { [weak self] bitmap in
            guard let self = self, serial == self.serial else { return }
            if let image = bitmap?.makeImage() {
                self.preview.show(image)
            } else {
                self.fit(nil)
            }
        }
    }

    /// The next file of the selection, or the one before; the first and the last are the ends.
    func step(_ direction: Int) {
        show(at: index + direction)
    }

    /// Leaves the file on show to a browser window, where it opens in the large view.
    func openInBrowser() {
        guard let url = file else { return }
        leavesFileToBrowser = true
        close()
        _ = (NSApp.delegate as? AppDelegate)?.openFromOutside([url])
    }

    // MARK: Keys

    override func keyDown(with event: NSEvent) {
        guard event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return super.keyDown(with: event) }
        switch event.specialKey {
        case .leftArrow?: step(-1)
        case .rightArrow?: step(1)
        case .carriageReturn?, .enter?: openInBrowser()
        default:
            // Esc, and the space bar that closes the preview of the Finder
            if event.keyCode == 53 || event.charactersIgnoringModifiers == " " {
                close()
            } else {
                super.keyDown(with: event)
            }
        }
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    func windowWillClose(_ notification: Notification) {
        serial += 1
        task?.cancel()
        task = nil
        preview.show(nil)
        FinderPreview.shared.panelDidClose(staysOpen: leavesFileToBrowser)
    }
}

// MARK: - Content

/// The content of the panel: the checkerboard on the artboard, and the drawing over it. Where a
/// very long artboard leaves room around itself the board goes on faintly and a dashed outline
/// marks the artboard, as in the large view.
final class FinderPreviewView: NSView {
    let board = CheckerboardView(tileSide: 12, opacity: 1)
    let surround = CheckerboardView(tileSide: 12, opacity: LargeImageView.surroundOpacity)
    private let outline = ArtboardOutlineView()
    private let drawing = NSView()
    let message = NSTextField(wrappingLabelWithString: NSLocalizedString("Nami can't show this file.", comment: "Preview panel opened from the Finder: the SVG file can't be read or drawn"))

    /// Where the artboard is, in the coordinates of this view; empty when the file can't be drawn.
    private(set) var artboard = NSRect.zero
    /// The drawing on show.
    private(set) var image: CGImage?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        drawing.layer = CALayer()
        drawing.wantsLayer = true
        drawing.layer?.contentsGravity = .resize
        message.alignment = .center
        message.textColor = .secondaryLabelColor
        message.isHidden = true
        message.translatesAutoresizingMaskIntoConstraints = false
        for view in [surround, board, outline, drawing, message] { addSubview(view) }
        NSLayoutConstraint.activate([
            message.centerXAnchor.constraint(equalTo: centerXAnchor),
            message.centerYAnchor.constraint(equalTo: centerYAnchor),
            message.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -48),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    // The keys go on to the panel.
    override var acceptsFirstResponder: Bool { true }

    /// Places an artboard of `size` in the middle of the view, without a drawing yet; nil shows
    /// the message of a file that can't be drawn.
    func layOut(drawing size: NSSize?) {
        show(nil)
        message.isHidden = size != nil
        guard let size = size else {
            artboard = .zero
            for view in [surround, board, outline, drawing] { view.isHidden = true }
            return
        }
        artboard = NSRect(x: ((bounds.width - size.width) / 2).rounded(), y: ((bounds.height - size.height) / 2).rounded(),
                          width: size.width, height: size.height)
        let hasSurround = artboard.size != bounds.size
        if hasSurround { surround.place(bounds, anchor: nil) }
        surround.isHidden = !hasSurround
        if outline.frame != bounds { outline.frame = bounds }
        outline.show(hasSurround ? artboard : nil)
        // The tiles start at the corner of the view, as those of the faint board
        board.place(artboard, anchor: CGPoint(x: -artboard.minX, y: bounds.maxY - artboard.minY))
        board.isHidden = false
        drawing.frame = artboard
        drawing.isHidden = false
    }

    /// Puts `image` on the artboard, on the tiles that set it off: the light ones as a rule, the
    /// dark ones under a light drawing. Nil clears the artboard.
    func show(_ image: CGImage?) {
        self.image = image
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        drawing.layer?.contents = image
        CATransaction.commit()
        guard let image = image else { return }
        let tiles = TransparencyFacts.read(NSImage(cgImage: image, size: artboard.size)).tiles
        board.tiles = tiles
        surround.tiles = tiles
        outline.tiles = tiles
    }
}
