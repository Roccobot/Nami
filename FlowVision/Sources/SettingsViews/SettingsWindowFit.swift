//
//  SettingsWindowFit.swift
//  Nami
//
//  The settings window takes the size of the pane it shows in one step, with its title in place.
//  The Settings package animates the change towards a height measured before the pane has its
//  width, when the notes that wrap still count as one line: the window stops up to 300 points
//  short and then jumps to its real height. Without animation the package never makes the window
//  smaller. So the package switches the panes with no animation, and the size is set here.
//

import Cocoa
import Settings

extension SettingsWindowController {
    /// From now on the window has the size of the pane it shows.
    func sizedToPanes() -> SettingsWindowController {
        if let window = window {
            objc_setAssociatedObject(self, &SettingsWindowFit.key, SettingsWindowFit(window), .OBJC_ASSOCIATION_RETAIN)
        }
        return self
    }
}

final class SettingsWindowFit: NSObject {
    fileprivate static var key: UInt8 = 0
    /// What the lowest screen leaves to a pane, under a title bar with its toolbar of about 90 points.
    static var tallestPane = max(400, (NSScreen.screens.map { $0.visibleFrame.height }.min() ?? 800) - 90)
    private weak var window: NSWindow?
    private var titleObservation: NSKeyValueObservation?

    init(_ window: NSWindow) {
        self.window = window
        super.init()
        // The package writes the title of the pane right after switching to it
        titleObservation = window.observe(\.title) { [weak self] _, _ in self?.fit() }
        // When it opens, the window takes back the saved frame, which can be of another pane
        NotificationCenter.default.addObserver(self, selector: #selector(fit), name: NSWindow.didBecomeKeyNotification, object: window)
    }

    /// Gives the window the size of the pane on show. The top edge stays where it is.
    @objc func fit() {
        guard let window = window, let content = window.contentView, let pane = content.subviews.last else { return }
        // The wrapping notes take their height once the pane has its width
        content.layoutSubtreeIfNeeded()
        let size = window.frameRect(forContentRect: NSRect(origin: .zero, size: pane.fittingSize)).size
        guard size != window.frame.size else { return }
        let top = window.frame.maxY
        window.setFrame(NSRect(x: window.frame.minX, y: top - size.height, width: size.width, height: size.height), display: false)
    }
}

extension NSViewController {
    /// Puts the pane in a scroll view, which matters only where the screen is lower than the pane:
    /// elsewhere the pane keeps its full height and nothing scrolls. Called last in viewDidLoad.
    func scrollsWhenTallerThanScreen() {
        let pane = view
        let scroll = NSScrollView()
        scroll.contentView = TopClipView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .none
        scroll.documentView = pane
        pane.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let wanted = scroll.heightAnchor.constraint(equalTo: pane.heightAnchor)
        // Weaker than the texts, which would shrink otherwise, and stronger than the fitting size
        wanted.priority = NSLayoutConstraint.Priority(100)
        NSLayoutConstraint.activate([
            pane.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            pane.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            pane.widthAnchor.constraint(equalTo: scroll.widthAnchor),
            scroll.heightAnchor.constraint(lessThanOrEqualToConstant: SettingsWindowFit.tallestPane),
            wanted
        ])
        view = scroll
    }
}

/// Keeps the top of the pane in place, instead of its bottom.
private final class TopClipView: NSClipView {
    override var isFlipped: Bool { true }
}
