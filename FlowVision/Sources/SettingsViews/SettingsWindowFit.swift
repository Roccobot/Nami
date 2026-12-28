//
//  SettingsWindowFit.swift
//  Nami
//
//  The settings window: as wide as its user left it, as tall as the pane it shows, never larger
//  than the screen in use.
//
//  - Width. The window opens `defaultWidth` wide and can be resized between `narrowestWidth`,
//    the width the panes are drawn for, and `widestWidth`. The grid of a pane gets its width
//    from the window, so in a wider window the notes wrap less and the pane is lower. The width
//    chosen is kept in `widthKey`.
//  - Height. The window is as tall as the pane on show is at that width. Where the screen is
//    lower, the window stops at the screen and the pane scrolls. The window can also be made
//    lower by hand, which lasts until another pane is on show.
//  - Place. Every time it opens, the window is in the middle of the screen in use. When a pane
//    changes the height, the title stays where it is and the window stays inside the screen.
//
//  The Settings package sizes the window for a pane only when it animates the change, towards a
//  height measured before the pane has its width, when the notes that wrap still count as one
//  line. So the package switches the panes with no animation, and the frame is set here.
//

import Cocoa
import Settings

extension SettingsWindowController {
    /// The settings window of Nami with these panes (see the heading of this file). A pane needs
    /// nothing of its own to scroll or to follow the width: it is all done here.
    static func fitted(panes: [SettingsPane]) -> SettingsWindowController {
        // The panes take their width before the window measures the first one: a checkbox
        // squeezed in the width of the xib keeps its two lines until its pane is shown again
        let width = SettingsWindowFit.chosenWidth
        for pane in panes {
            pane.scrollsInSettingsWindow()
            SettingsWindowFit.widen(pane.view, for: width)
        }
        let controller = SettingsWindowController(panes: panes, animated: false, hidesToolbarForSingleItem: true)
        if let window = controller.window {
            window.styleMask.insert(.resizable)
            // The green button makes the window as large as it can be: settings have no full screen
            window.collectionBehavior.insert(.fullScreenNone)
            objc_setAssociatedObject(controller, &SettingsWindowFit.key, SettingsWindowFit(window), .OBJC_ASSOCIATION_RETAIN)
        }
        return controller
    }

    var fit: SettingsWindowFit? {
        objc_getAssociatedObject(self, &SettingsWindowFit.key) as? SettingsWindowFit
    }

    /// Shows the window: in the middle of the screen in use when it was closed, where it is otherwise.
    func open(pane: Settings.PaneIdentifier? = nil) {
        let wasOpen = window?.isVisible == true
        // The screen of the window the settings are asked from, before this one takes the keyboard
        let screen = NSApp.keyWindow?.screen ?? NSApp.mainWindow?.screen ?? NSScreen.main
        show(pane: pane)
        if !wasOpen { fit?.place(inTheMiddleOf: screen) }
    }
}

final class SettingsWindowFit: NSObject {
    fileprivate static var key: UInt8 = 0
    /// The width of the window chosen by hand, in points.
    static let widthKey = "settingsWindowWidth"
    /// The width the panes are drawn for in their xibs: a grid of 450 points between two margins of 30.
    static let narrowestWidth: CGFloat = 510
    static let defaultWidth: CGFloat = 680
    static let widestWidth: CGFloat = 780
    /// What is left of a pane on a very low screen, and how low the window goes by hand.
    static let lowestHeight: CGFloat = 200
    /// The two margins of a pane drawn in a xib: its grid is this much narrower than the window.
    static let gridMargins: CGFloat = 60

    /// For the checks: the area to treat as the screen in use, in place of the real one.
    var screenArea: NSRect?

    private weak var window: NSWindow?
    private var titleObservation: NSKeyValueObservation?
    /// The height of the pane on show chosen by hand, lower than the pane itself.
    private var chosenHeight: CGFloat?
    private var heightBeforeResize: CGFloat?
    private var isPlacing = false

    init(_ window: NSWindow) {
        self.window = window
        super.init()
        // The package writes the title of the pane right after switching to it
        titleObservation = window.observe(\.title) { [weak self] _, _ in
            self?.chosenHeight = nil
            self?.fit()
            self?.showTop()
        }
        let center = NotificationCenter.default
        // The package gives the window its saved frame when it shows it, which can be of another pane
        center.addObserver(self, selector: #selector(fit), name: NSWindow.didBecomeKeyNotification, object: window)
        center.addObserver(self, selector: #selector(widthChanged), name: NSWindow.didResizeNotification, object: window)
        center.addObserver(self, selector: #selector(resizeStarted), name: NSWindow.willStartLiveResizeNotification, object: window)
        center.addObserver(self, selector: #selector(resizeEnded), name: NSWindow.didEndLiveResizeNotification, object: window)
    }

    /// Gives the window the size of the pane on show. The title stays where it is.
    @objc func fit() {
        place(in: area(of: nil), centered: false)
    }

    /// The same, in the middle of a screen: what happens every time the window opens.
    func place(inTheMiddleOf screen: NSScreen?) {
        chosenHeight = nil
        place(in: area(of: screen), centered: true)
        showTop()
    }

    /// A pane that scrolls begins from its top.
    private func showTop() {
        guard let scroll = window?.contentView?.subviews.last as? NSScrollView else { return }
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    private func area(of screen: NSScreen?) -> NSRect {
        screenArea ?? (screen ?? window?.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 720)
    }

    /// The width chosen by hand, or the default one, within what the panes and the screen allow.
    private func width(in area: NSRect) -> CGFloat {
        max(min(Self.chosenWidth, area.width), Self.narrowestWidth)
    }

    /// The width chosen by hand, or the default one, within what the panes allow.
    static var chosenWidth: CGFloat {
        let chosen = (UserDefaults.standard.object(forKey: widthKey) as? Double).map { CGFloat($0) } ?? defaultWidth
        return max(min(chosen, widestWidth), narrowestWidth)
    }

    private func place(in area: NSRect, centered: Bool) {
        guard let window = window, let content = window.contentView, let pane = content.subviews.last, !isPlacing else { return }
        isPlacing = true
        defer { isPlacing = false }
        // The title bar and the toolbar
        let bars = window.frame.height - window.contentRect(forFrameRect: window.frame).height
        let top = window.frame.maxY, middle = window.frame.midX
        let width = self.width(in: area)
        // The pane takes its width first: the notes wrap for it, and only then it has its height
        Self.widen(pane, for: width)
        if abs(window.frame.width - width) > 0.5 {
            window.setFrame(NSRect(x: window.frame.minX, y: window.frame.minY, width: width, height: window.frame.height), display: false)
        }
        Self.settle(content)
        let whole = Self.height(of: pane, wide: width)
        let tallest = max(area.height - bars, Self.lowestHeight)
        let height = min(whole, tallest, chosenHeight ?? .greatestFiniteMagnitude)
        window.contentMinSize = NSSize(width: Self.narrowestWidth, height: min(whole, Self.lowestHeight))
        window.contentMaxSize = NSSize(width: Self.widestWidth, height: whole)

        var frame = NSRect(x: (middle - width / 2).rounded(), y: top - height - bars, width: width, height: height + bars)
        if centered {
            frame.origin = NSPoint(x: (area.midX - frame.width / 2).rounded(), y: (area.midY - frame.height / 2).rounded())
        }
        // Inside the screen, and the title before the bottom where the two cannot both be
        frame.origin.x = max(min(frame.minX, area.maxX - frame.width), area.minX)
        frame.origin.y = min(max(frame.minY, area.minY), area.maxY - frame.height)
        if frame != window.frame {
            window.setFrame(frame, display: window.isVisible)
        }
    }

    /// Gives the grids of a pane the width that a window `width` wide leaves them. In the xibs
    /// the width of a grid is a constant, which keeps its texts from pushing the window wider.
    static func widen(_ pane: NSView, for width: CGFloat) {
        let page = (pane as? NSScrollView)?.documentView ?? pane
        let wanted = min(max(width, narrowestWidth), widestWidth) - gridMargins
        for grid in page.subviews.compactMap({ $0 as? NSGridView }) {
            for fixed in grid.constraints where fixed.firstItem === grid && fixed.firstAttribute == .width
                && fixed.secondItem == nil && fixed.relation == .equal && fixed.constant != wanted {
                fixed.constant = wanted
            }
        }
    }

    /// Lays a pane out until its notes have wrapped for the width they got. A note takes the
    /// height for a new width on the pass after the one that gave it the width, and a note
    /// inside a nested view one pass later still, so every view is asked again each time.
    static func settle(_ view: NSView) {
        func ask(_ view: NSView) {
            view.needsLayout = true
            view.subviews.forEach(ask)
        }
        for _ in 0..<3 {
            ask(view)
            view.layoutSubtreeIfNeeded()
        }
    }

    /// The height of a pane that is `width` wide, once it has been laid out at that width.
    static func height(of pane: NSView, wide width: CGFloat) -> CGFloat {
        let page = (pane as? NSScrollView)?.documentView ?? pane
        let fixed = page.widthAnchor.constraint(equalToConstant: width)
        fixed.isActive = true
        defer { fixed.isActive = false }
        return ceil(page.fittingSize.height)
    }

    // MARK: Resizing by hand

    /// While the window changes width, the grid of the pane follows it.
    @objc private func widthChanged() {
        guard !isPlacing, let content = window?.contentView, let pane = content.subviews.last else { return }
        Self.widen(pane, for: content.frame.width)
    }

    @objc private func resizeStarted() {
        heightBeforeResize = window?.contentView?.frame.height
    }

    @objc private func resizeEnded() {
        guard let window = window, let content = window.contentView, let pane = content.subviews.last else { return }
        let size = content.frame.size
        UserDefaults.standard.set(Double(size.width), forKey: Self.widthKey)
        // Only a drag that changed the height chooses one: after a drag of a side, the window
        // follows the pane, whose height changes with its width
        if let before = heightBeforeResize, abs(before - size.height) > 0.5 {
            let whole = Self.height(of: pane, wide: size.width)
            let tallest = max(area(of: nil).height - (window.frame.height - size.height), Self.lowestHeight)
            chosenHeight = size.height < min(whole, tallest) - 0.5 ? size.height : nil
        }
        heightBeforeResize = nil
        fit()
    }
}

extension NSViewController {
    /// Makes a settings pane ready for the window of Nami: the pane can be wider than it was
    /// drawn, and it is in a scroll view, which matters only where the window is lower than the
    /// pane. Called once, by `SettingsWindowController.fitted(panes:)`.
    func scrollsInSettingsWindow() {
        guard !((view as? NSScrollView)?.contentView is TopClipView) else { return }
        let pane = view
        // A pane with a width of its own keeps it as its least width
        for fixed in pane.constraints where fixed.firstItem === pane && fixed.firstAttribute == .width
            && fixed.secondItem == nil && fixed.relation == .equal {
            fixed.isActive = false
            pane.widthAnchor.constraint(greaterThanOrEqualToConstant: fixed.constant).isActive = true
        }
        // In a pane drawn in a xib the margins around the grid are stronger than a resize by
        // hand, and would hold the window at the width of the grid: they give way, and the grid
        // gets its width from the window (SettingsWindowFit.widen)
        for grid in pane.subviews.compactMap({ $0 as? NSGridView }) {
            for margin in pane.constraints where (margin.firstItem === grid || margin.secondItem === grid)
                && (margin.firstAttribute == .leading || margin.firstAttribute == .trailing) && margin.priority != .required {
                margin.priority = .defaultLow
            }
        }

        let scroll = NSScrollView()
        scroll.contentView = TopClipView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .none
        // The scroll view becomes the view of the pane before it gets the old one: the other
        // way round the controller would stay the next responder of both, in a chain with no end
        view = scroll
        scroll.documentView = pane
        pane.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false

        // A pane lower than the window fills it. Weaker than the texts, which would shrink
        // otherwise, and than a resize by hand
        let filled = scroll.heightAnchor.constraint(equalTo: pane.heightAnchor)
        filled.priority = NSLayoutConstraint.Priority(100)
        NSLayoutConstraint.activate([
            pane.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            pane.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            pane.widthAnchor.constraint(equalTo: scroll.widthAnchor),
            filled
        ])
    }
}

/// Keeps the top of the pane in place, instead of its bottom.
private final class TopClipView: NSClipView {
    override var isFlipped: Bool { true }
}
