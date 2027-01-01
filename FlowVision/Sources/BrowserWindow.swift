//
//  BrowserWindow.swift
//  Nami
//
//  The window with the thumbnails or an image. Its tabs are those of macOS, with their group, their
//  menu items and their keys, but the bar that macOS draws for them under the toolbar never shows:
//  Nami draws the tabs itself, at the bottom (PanelStrip.swift).
//

import Cocoa

final class BrowserWindow: NSWindow {

    private var panelWatch: PanelWatch?

    // MARK: The tab bar of macOS

    /// macOS adds its tab bar as an accessory of the title bar. Hidden, it takes no room, and the
    /// group of the tabs works as with the bar on show.
    override func addTitlebarAccessoryViewController(_ childViewController: NSTitlebarAccessoryViewController) {
        childViewController.isHidden = true
        super.addTitlebarAccessoryViewController(childViewController)
    }

    override func insertTitlebarAccessoryViewController(_ childViewController: NSTitlebarAccessoryViewController, at index: Int) {
        childViewController.isHidden = true
        super.insertTitlebarAccessoryViewController(childViewController, at: index)
    }

    /// 'Show Tab Bar' has nothing to show.
    override func toggleTabBar(_ sender: Any?) {}

    // MARK: The tabs at the bottom

    override var title: String {
        didSet { if title != oldValue { lookAtPanels(anew: true) } }
    }

    override func addTabbedWindow(_ window: NSWindow, ordered: NSWindow.OrderingMode) {
        super.addTabbedWindow(window, ordered: ordered)
        lookAtPanels()
    }

    override func makeKeyAndOrderFront(_ sender: Any?) {
        super.makeKeyAndOrderFront(sender)
        lookAtPanels()
    }

    /// macOS calls it after every event, for the windows on screen.
    override func update() {
        super.update()
        lookAtPanels()
    }

    override func close() {
        panelWatch = nil
        super.close()
    }

    /// Draws the tabs again in every window of the group, if they changed; `anew` if it is the name of
    /// one of them that did.
    func lookAtPanels(anew: Bool = false) {
        guard windowController is WindowController else { return }
        let watch = panelWatch ?? PanelWatch(self)
        panelWatch = watch
        watch.look(anew: anew)
    }

    // MARK: What is under the title bar

    /// Over an image the title bar is hidden but for its three buttons, and what is left of it still
    /// takes what happens there. A click moves the window, as on any title bar; the wheel, the
    /// gestures and the other buttons of the mouse are for the image below.
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .scrollWheel, .magnify, .rotate, .smartMagnify, .rightMouseDown, .rightMouseUp, .rightMouseDragged, .otherMouseDown, .otherMouseUp, .otherMouseDragged:
            guard let target = viewUnderHiddenBar(event) else { break }
            switch event.type {
            case .scrollWheel: target.scrollWheel(with: event)
            case .magnify: target.magnify(with: event)
            case .rotate: target.rotate(with: event)
            case .smartMagnify: target.smartMagnify(with: event)
            case .rightMouseDown: target.rightMouseDown(with: event)
            case .rightMouseUp: target.rightMouseUp(with: event)
            case .rightMouseDragged: target.rightMouseDragged(with: event)
            case .otherMouseDown: target.otherMouseDown(with: event)
            case .otherMouseUp: target.otherMouseUp(with: event)
            default: target.otherMouseDragged(with: event)
            }
            return
        default: break
        }
        super.sendEvent(event)
    }

    private func viewUnderHiddenBar(_ event: NSEvent) -> NSView? {
        guard (windowController as? WindowController)?.showsWindowButtonsAlone == true, let content = contentView, let frame = content.superview,
              let hit = frame.hitTest(event.locationInWindow), !hit.isDescendant(of: content),
              event.locationInWindow.y > self.frame.height - WindowController.titleBarRevealHeight else { return nil }
        return content.hitTest(frame.convert(event.locationInWindow, from: nil))
    }
}

/// Tells when the tabs of a window change: one comes, goes or takes another place.
private final class PanelWatch {
    private weak var window: BrowserWindow?
    private weak var group: NSWindowTabGroup?
    private var observation: NSKeyValueObservation?
    private var shown: [ObjectIdentifier] = []

    init(_ window: BrowserWindow) { self.window = window }

    func look(anew: Bool) {
        guard let window = window else { return }
        let now = window.tabGroup
        if now !== group {
            group = now
            observation = now?.observe(\.windows) { [weak self] _, _ in
                // Once the move is over: macOS is still at it here
                DispatchQueue.main.async { self?.look(anew: false) }
            }
        }
        let panels = now?.windows ?? [window]
        let ids = panels.map { ObjectIdentifier($0) }
        guard anew || ids != shown else { return }
        shown = ids
        for case let controller as WindowController in panels.map(\.windowController) { controller.settlePanels() }
    }
}
