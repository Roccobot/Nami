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
        queue.async { [weak anchorWindow] in
            let info = ScandaglioReader.read(url: url)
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

        panel.layoutSubtreeIfNeeded()
        let size = NSSize(width: panel.fittingSize.width, height: min(panel.fittingSize.height, maxHeight))
        let frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        window.setFrame(frame, display: false)
        window.contentMinSize = size
        window.contentMaxSize = size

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

// MARK: - Large view overlay

extension LargeImageView {

    /// Adds the overlay where the EXIF text was, at the bottom right, hidden until I or the info button.
    func installScandaglioPanel() {
        let panel = ScandaglioPanel(style: .overlay)
        panel.isHidden = true
        addSubview(panel)
        let top = panel.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 15)
        top.priority = .defaultHigh
        NSLayoutConstraint.activate([
            panel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -15),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -15),
            top,
        ])
        scandaglioPanel = panel
    }

    /// Shows the information of `url`, or of the current file, in the overlay.
    func refreshScandaglio(url: URL? = nil) {
        scandaglioPanel?.load(url: url ?? URL(string: file.path))
    }
}
