import AppKit
import SwiftUI
import NamiConvertCore

/// Window ready to be opened from a menu item of an AppKit app.
///
///     let wc = NamiConvertWindowController(urls: selectedURLs)
///     wc.showWindow(nil)
///
/// Keep a reference to the controller while the window is open.
public final class NamiConvertWindowController: NSWindowController, NSWindowDelegate {
    public let model: ConversionModel
    /// Called when the window closes, to release the reference.
    public var onClose: (() -> Void)?

    /// A batch is running in this window.
    public var isConverting: Bool { model.isRunning }

    public convenience init(urls: [URL], recipe: Recipe = Recipe(), converter: NamiConverter = NamiConverter(),
                            store: ConverterStore = .shared) {
        self.init(model: ConversionModel(urls: urls, recipe: recipe, converter: converter, store: store))
    }

    public init(model: ConversionModel) {
        self.model = model
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1_280, height: 800),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = L10n.t("window.title")
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 1_060, height: 640)
        window.isOpaque = false
        window.backgroundColor = .clear
        // A window of its own in any app: never a tab of the windows of the app that opens it.
        window.tabbingMode = .disallowed

        let hosting = NSHostingView(rootView: NamiConvertView(model: model))
        window.contentView = Self.translucentContainer(for: hosting)
        window.center()
        super.init(window: window)
        window.delegate = self
        model.window = window
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The window opens as large as the screen in use allows: the one of the window it is opened
    /// from, or the one with the pointer.
    public override func showWindow(_ sender: Any?) {
        if let window = window, !window.isVisible { fill(Self.screenInUse()) }
        super.showWindow(sender)
    }

    /// Gives the window the whole visible area of a screen.
    public func fill(_ screen: NSScreen?) {
        guard let window = window, let area = (screen ?? NSScreen.main)?.visibleFrame else { return }
        window.setFrame(area, display: false)
    }

    static func screenInUse() -> NSScreen? {
        if let screen = NSApp.keyWindow?.screen ?? NSApp.mainWindow?.screen { return screen }
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
    }

    /// Translucent background: Liquid Glass from macOS 26, window material before.
    static func translucentContainer(for content: NSView) -> NSView {
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 0
            glass.contentView = content
            return glass
        }
        let effect = NSVisualEffectView()
        effect.material = .underWindowBackground
        effect.blendingMode = .behindWindow
        effect.state = .followsWindowActiveState
        content.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            content.topAnchor.constraint(equalTo: effect.topAnchor),
            content.bottomAnchor.constraint(equalTo: effect.bottomAnchor)
        ])
        return effect
    }

    /// Closing the window stops the batch, so it asks first.
    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard model.isRunning, !model.isStopping else { return true }
        let alert = NSAlert()
        alert.messageText = L10n.t("close.question")
        alert.informativeText = L10n.t("close.detail")
        // The answer that changes nothing is the default one.
        alert.addButton(withTitle: L10n.t("close.continue"))
        alert.addButton(withTitle: L10n.t("close.stop"))
        alert.beginSheetModal(for: sender) { [weak self] response in
            guard response == .alertSecondButtonReturn else { return }
            self?.model.stop()
            sender.close()
        }
        return false
    }

    public func windowWillClose(_ notification: Notification) {
        model.stop()
        model.stopScan()
        model.releasePictures()
        onClose?()
    }
}
