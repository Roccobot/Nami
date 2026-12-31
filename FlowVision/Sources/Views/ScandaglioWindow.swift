//
//  ScandaglioWindow.swift
//  Nami
//
//  Scandaglio in Nami's two places: the 'Information' window of a single image or video (I in the
//  grid, U in the large view, Get Info in the menus) and the overlay of the large view (I and the
//  info button), which takes the place of the EXIF text.
//
//  The window opens with every field, as tall as they are or as the screen allows. Its height can be
//  changed by hand and its width can't.
//

import Cocoa

final class ScandaglioWindowController: NSWindowController, NSWindowDelegate {

    private static var openControllers: [ScandaglioWindowController] = []
    private static let queue = DispatchQueue(label: "Nami.Scandaglio.window", qos: .userInitiated)
    /// By hand the window gets as low as this; what does not fit scrolls.
    private static let leastHeight: CGFloat = 160

    /// Reads `url` off the main thread, then opens its window over `anchorWindow`.
    static func show(url: URL, anchorWindow: NSWindow?) {
        queue.async { [weak anchorWindow] in
            let info = ScandaglioReader.read(url: url, extended: true)
            DispatchQueue.main.async { present(info, anchorWindow: anchorWindow) }
        }
    }

    @discardableResult
    static func present(_ info: ScandaglioInfo, anchorWindow: NSWindow?) -> NSWindow {
        let panel = ScandaglioPanel(style: .window)
        panel.show(info)
        let content = ScandaglioContentController(panel: panel)

        let window = InfoWindow(contentRect: .zero, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
        window.title = ScandaglioText.information
        window.contentViewController = content
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]

        let screen = anchorWindow?.screen ?? NSScreen.main
        fit(window, to: panel, on: screen)
        let frame = window.frame
        panel.onLayoutChange = { [weak window, weak panel] in
            guard let window, let panel else { return }
            fit(window, to: panel, on: window.screen)
        }

        let controller = ScandaglioWindowController(window: window)
        window.delegate = controller
        if let anchor = anchorWindow {
            let offset = CGFloat((openControllers.count % 8) * 22)
            let origin = NSPoint(x: anchor.frame.midX - frame.width / 2 + offset, y: anchor.frame.midY - frame.height / 2 - offset)
            window.setFrameOrigin(inside(screen, NSRect(origin: origin, size: frame.size)).origin)
        } else {
            window.center()
        }
        openControllers.append(controller)
        // A block that opens in the window makes the panel taller, and the window can follow by hand
        panel.postsFrameChangedNotifications = true
        controller.panelWatch = NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: panel, queue: nil) { [weak window, weak panel] _ in
            guard let window, let panel else { return }
            limit(window, to: panel.frame.size)
        }
        controller.showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        return window
    }

    private var panelWatch: NSObjectProtocol?

    /// Sizes the window to the panel, as far as the screen allows, keeping its top edge in place.
    private static func fit(_ window: NSWindow, to panel: ScandaglioPanel, on screen: NSScreen?) {
        panel.layoutSubtreeIfNeeded()
        let whole = panel.fittingSize
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: whole))
        if let area = screen?.visibleFrame { frame.size.height = min(frame.height, area.height) }
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        limit(window, to: whole)
        window.setFrame(window.isVisible ? inside(screen, frame) : frame, display: window.isVisible)
    }

    /// By hand only the height changes, up to the whole panel.
    private static func limit(_ window: NSWindow, to whole: NSSize) {
        window.contentMinSize = NSSize(width: whole.width, height: min(whole.height, leastHeight))
        window.contentMaxSize = whole
    }

    /// The same frame moved inside the screen, with its title bar in sight.
    private static func inside(_ screen: NSScreen?, _ frame: NSRect) -> NSRect {
        guard let area = screen?.visibleFrame else { return frame }
        var frame = frame
        frame.origin.x = max(area.minX, min(frame.minX, area.maxX - frame.width))
        frame.origin.y = min(max(frame.minY, area.minY), area.maxY - frame.height)
        return frame
    }

    func windowWillClose(_ notification: Notification) {
        panelWatch.map(NotificationCenter.default.removeObserver)
        panelWatch = nil
        Self.openControllers.removeAll { $0 === self }
    }
}

/// Esc closes it. The window answers by itself: with nothing in it that takes the keys, the key would
/// stop here and never get to its controller.
final class InfoWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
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
