//
//  ScandaglioWindow.swift
//  Nami
//
//  Scandaglio in Nami's two places: the 'Information' window of a single image or video (I in the
//  grid, U in the large view, Get Info in the menus) and the overlay of the large view (I and the
//  info button), which takes the place of the EXIF text.
//

import Cocoa

final class ScandaglioWindowController: NSWindowController, NSWindowDelegate {

    private static var openControllers: [ScandaglioWindowController] = []
    private static let queue = DispatchQueue(label: "Nami.Scandaglio.window", qos: .userInitiated)
    private static let maxHeight: CGFloat = 640

    /// Reads `url` off the main thread, then opens its window over `anchorWindow`.
    static func show(url: URL, anchorWindow: NSWindow?) {
        let extended = ScandaglioPanel.isExtended
        queue.async { [weak anchorWindow] in
            let info = ScandaglioReader.read(url: url, extended: extended)
            DispatchQueue.main.async { present(info, anchorWindow: anchorWindow) }
        }
    }

    private static func present(_ info: ScandaglioInfo, anchorWindow: NSWindow?) {
        let panel = ScandaglioPanel(style: .window)
        panel.show(info)
        let content = ScandaglioContentController(panel: panel)

        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.title = ScandaglioText.information
        window.contentViewController = content
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]

        fit(window, to: panel)
        let frame = window.frame
        panel.onLayoutChange = { [weak window, weak panel] in
            guard let window, let panel else { return }
            fit(window, to: panel)
        }

        let controller = ScandaglioWindowController(window: window)
        window.delegate = controller
        if let anchor = anchorWindow {
            let offset = CGFloat((openControllers.count % 8) * 22)
            window.setFrameOrigin(NSPoint(x: anchor.frame.midX - frame.width / 2 + offset,
                                          y: anchor.frame.midY - frame.height / 2 - offset))
        } else {
            window.center()
        }
        openControllers.append(controller)
        controller.showWindow(nil)
        window.makeKeyAndOrderFront(nil)
    }

    /// Sizes the window to the panel, up to the maximum height, keeping its top edge in place.
    private static func fit(_ window: NSWindow, to panel: ScandaglioPanel) {
        panel.layoutSubtreeIfNeeded()
        let size = NSSize(width: panel.fittingSize.width, height: min(panel.fittingSize.height, maxHeight))
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        if window.isVisible { frame = window.constrainFrameRect(frame, to: window.screen) }
        window.contentMinSize = size
        window.contentMaxSize = size
        window.setFrame(frame, display: window.isVisible)
    }

    func windowWillClose(_ notification: Notification) {
        Self.openControllers.removeAll { $0 === self }
    }

    // Esc closes the window, as in the other info window.
    override func cancelOperation(_ sender: Any?) {
        window?.performClose(nil)
    }
}

/// The window's content: the panel in a scroll view, inside a plain view that can host the toast.
private final class ScandaglioContentController: NSViewController {
    private let panel: ScandaglioPanel

    init(panel: ScandaglioPanel) {
        self.panel = panel
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func loadView() {
        let container = NSView()
        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        let document = ScandaglioFlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(panel)
        scroll.documentView = document
        container.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: container.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            panel.topAnchor.constraint(equalTo: document.topAnchor),
            panel.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            panel.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: document.trailingAnchor),
        ])
        view = container
    }

    override func cancelOperation(_ sender: Any?) {
        view.window?.performClose(nil)
    }
}

private final class ScandaglioFlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// The overlay's scroll view. When the whole card fits, the wheel goes on to the large view, as
/// it did over the EXIF text.
private final class ScandaglioOverlayScroll: NSScrollView {
    /// The frosted glass below, a view of its own because blurring needs what is behind it, and
    /// this view cuts its content to rounded corners.
    let glass = NSVisualEffectView()

    override var isHidden: Bool {
        didSet { glass.isHidden = isHidden }
    }

    var canScroll: Bool {
        guard let document = documentView else { return false }
        return document.frame.height > contentView.bounds.height + 0.5
    }

    override func scrollWheel(with event: NSEvent) {
        if canScroll {
            super.scrollWheel(with: event)
        } else {
            nextResponder?.scrollWheel(with: event)
        }
    }
}

// MARK: - Large view overlay

extension LargeImageView {

    /// Adds the overlay where the EXIF text was, at the bottom right, hidden until I or the info button.
    /// The card sits in a scroll view as tall as the card, so the extended information scrolls
    /// when it does not fit the large view.
    func installScandaglioPanel() {
        let panel = ScandaglioPanel(style: .overlay)
        let host = ScandaglioOverlayScroll()
        host.translatesAutoresizingMaskIntoConstraints = false
        host.drawsBackground = false
        host.borderType = .noBorder
        // No automatic inset for a title bar over the image: it is there even while the bar is
        // hidden, and would push the card below the top edge of its glass
        host.automaticallyAdjustsContentInsets = false
        host.hasVerticalScroller = true
        host.autohidesScrollers = true
        host.scrollerStyle = .overlay
        host.appearance = NSAppearance(named: .darkAqua)
        host.wantsLayer = true
        host.layer?.cornerRadius = 12
        host.layer?.masksToBounds = true
        host.isHidden = true

        let glass = host.glass
        glass.translatesAutoresizingMaskIntoConstraints = false
        glass.appearance = NSAppearance(named: .darkAqua)
        glass.material = .hudWindow
        glass.blendingMode = .withinWindow
        glass.state = .active
        glass.maskImage = Self.roundedMask(radius: 12)
        addSubview(glass)

        let document = ScandaglioFlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(panel)
        host.documentView = document
        addSubview(host)
        panel.host = host
        panel.isHidden = true

        // Below the text fields' compression resistance: the card keeps its height and scrolls.
        let fit = host.heightAnchor.constraint(equalTo: panel.heightAnchor)
        fit.priority = NSLayoutConstraint.Priority(700)
        NSLayoutConstraint.activate([
            host.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -ScandaglioRoom.margin),
            host.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -ScandaglioRoom.margin),
            host.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: ScandaglioRoom.margin),
            host.widthAnchor.constraint(equalTo: panel.widthAnchor),
            fit,
            glass.topAnchor.constraint(equalTo: host.topAnchor),
            glass.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            document.topAnchor.constraint(equalTo: host.contentView.topAnchor),
            document.leadingAnchor.constraint(equalTo: host.contentView.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: host.contentView.trailingAnchor),
            panel.topAnchor.constraint(equalTo: document.topAnchor),
            panel.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            panel.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: document.trailingAnchor),
        ])
        scandaglioPanel = panel
        panel.onLeastHeightChange = { [weak self] in self?.updateScandaglioRoom() }
    }

    /// The shape of the glass: a rounded square that stretches from its middle.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    /// Hides the overlay while the view is too small for it, and brings it back as soon as there
    /// is room again, at every step of a resize. Whether the overlay is on does not change.
    func updateScandaglioRoom() {
        guard let panel = scandaglioPanel else { return }
        panel.hasRoom = ScandaglioRoom.fits(least: NSSize(width: ScandaglioPanel.contentWidth + ScandaglioPanel.inset * 2, height: panel.leastHeight),
                                            in: bounds.size)
    }

    /// Whether `event` lands on the overlay while it is on screen.
    func scandaglioCovers(_ event: NSEvent) -> Bool {
        guard let host = scandaglioPanel?.host, !host.isHiddenOrHasHiddenAncestor, host.window === event.window else { return false }
        return host.bounds.contains(host.convert(event.locationInWindow, from: nil))
    }

    /// Whether the wheel should scroll the overlay instead of the image: it is over the overlay
    /// and the overlay has more than it shows.
    func scandaglioTakesScroll(_ event: NSEvent) -> Bool {
        guard scandaglioCovers(event), let host = scandaglioPanel?.host as? ScandaglioOverlayScroll else { return false }
        return host.canScroll
    }

    /// Shows the information of `url`, or of the current file, in the overlay.
    func refreshScandaglio(url: URL? = nil) {
        scandaglioPanel?.load(url: url ?? URL(string: file.path))
    }
}
