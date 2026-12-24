//
//  TitleBarAutoHide.swift
//  Nami
//
//  'Auto Hide Toolbar': the title bar of a browser window hides and comes back as one piece.
//  Hiding the toolbar alone leaves the tab bar on screen, 8 points higher than its place under
//  the toolbar, so it jumps each time the toolbar shows. Here the view that holds the whole title
//  bar (window buttons, toolbar, tab bar) hides: the setting hides the bar, and tabs stay
//  available. The content already runs under the title bar (fullSizeContentView), so the image
//  never moves.
//
//  AppKit has no public name for that view: it is the one two levels above the close button. In
//  a macOS that arranges the title bar in another way, only the toolbar and the window buttons
//  hide.
//

import Cocoa

extension WindowController {

    /// The strip along the top edge of the window that brings the title bar back.
    static let titleBarRevealHeight: CGFloat = 40

    /// The view that holds the whole title bar. In full screen macOS moves it to a window of its own.
    private var titleBarContainer: NSView? {
        guard let container = window?.standardWindowButton(.closeButton)?.superview?.superview,
              container !== window?.contentView?.superview else { return nil }
        return container
    }

    var isTitleBarShown: Bool {
        window?.toolbar?.isVisible == true && titleBarContainer?.isHidden != true
    }

    var isTitleBarHidden: Bool {
        window?.toolbar?.isVisible == false && titleBarContainer?.isHidden != false
    }

    /// The height of the title bar when it shows: the toolbar, and the tab bar when there are tabs.
    var titleBarHeight: CGFloat {
        let accessories = window?.titlebarAccessoryViewControllers.filter { !$0.isHidden } ?? []
        return accessories.reduce(Self.titleBarRevealHeight) { $0 + $1.view.frame.height }
    }

    /// The bottom edge of the title bar on show, in the coordinates of the window; nil while hidden.
    private var titleBarBottom: CGFloat? {
        guard isTitleBarShown, let window = window, let container = titleBarContainer,
              let host = container.window else { return nil }
        let frame = host.convertToScreen(container.convert(container.bounds, to: nil))
        return window.convertFromScreen(frame).minY
    }

    /// Whether a point of the window belongs to the title bar: the strip that brings it back and,
    /// while it shows, the whole of it.
    func isPointInTitleBar(_ point: NSPoint) -> Bool {
        guard let window = window else { return false }
        return point.y > min(window.frame.height - Self.titleBarRevealHeight, titleBarBottom ?? .infinity)
    }

    /// Shows or hides the title bar by the position of the pointer: it comes back at the top edge
    /// of the window, and stays while the pointer is on it, tabs included.
    func updateTitleBar() {
        guard globalVar.autoHideToolbar, let window = window else { return }
        // From the screen: in full screen the title bar is another window, with its own coordinates
        let point = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        let size = window.frame.size
        let isInside = point.x >= 0 && point.x <= size.width && point.y <= size.height
        if isInside && point.y > size.height - Self.titleBarRevealHeight {
            showTitleBar()
        } else if window.styleMask.contains(.fullScreen) {
            if !isPointInTitleBar(NSPoint(x: point.x, y: point.y + 20)) { hideTitleBar() }
        } else if !isInside || !isPointInTitleBar(point) {
            hideTitleBar()
        }
    }

    /// Hides or shows the title bar as a whole. Before it shows, the toolbar and the tab bar take
    /// their places, so nothing slides on screen.
    func setTitleBarContainer(hidden: Bool) {
        guard let container = titleBarContainer else { return }
        if !hidden { container.superview?.layoutSubtreeIfNeeded() }
        container.isHidden = hidden
        // Tabs may have come or gone while it was hidden, and the buttons go below them
        if !hidden { (window?.contentViewController as? PaneContainerViewController)?.layoutPaneCloseButtons() }
    }

    /// Entering or leaving full screen, macOS moves the title bar and can show it again.
    func reapplyTitleBar() {
        guard globalVar.autoHideToolbar, let toolbar = window?.toolbar else { return }
        setTitleBarContainer(hidden: !toolbar.isVisible)
        updateTitleBar()
    }

    /// Every tab is a window with a title bar of its own: the other tabs follow the one on show,
    /// so choosing one doesn't make the bar blink. Just after, because a toolbar takes a few
    /// milliseconds to lay out.
    func matchTitleBarOfOtherTabs() {
        guard let window = window, let tabs = window.tabbedWindows, tabs.count > 1,
              window.tabGroup?.selectedWindow === window else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self = self, self.window?.tabGroup?.selectedWindow === self.window else { return }
            for case let other as WindowController in (self.window?.tabbedWindows ?? []).map(\.windowController) where other !== self {
                if self.isTitleBarShown { other.showTitleBar() } else { other.hideTitleBar() }
            }
        }
    }
}
