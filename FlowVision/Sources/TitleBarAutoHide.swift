//
//  TitleBarAutoHide.swift
//  Nami
//
//  'Auto-hide': the title bar of a browser window hides and comes back as one piece, never, only
//  while the window shows an image or a video, or always.
//  Hiding the toolbar alone (isVisible of NSToolbar) leaves the tab bar on screen, 8 points higher
//  than its place under the toolbar, makes the window shorter where the content is below the bar,
//  and goes to every tab of the window, the ones with the thumbnails too. Here the view that holds
//  the whole title bar (window buttons, toolbar, tab bar) hides, and the toolbar stays as it is.
//  While the bar hides by itself the content runs under it (fullSizeContentView), so the image
//  never moves; while it stays, the content is below it.
//
//  In full screen macOS moves the title bar to a window of its own. The same view hides there too,
//  and the same strip brings it back: with the option of macOS (autoHideToolbar of
//  NSApplication.PresentationOptions) and a menu bar always on screen, the content goes down as soon
//  as the pointer is near the top, over an empty strip, and the title bar comes only later.
//
//  AppKit has no public name for that view: it is the one two levels above the close button. In
//  a macOS that arranges the title bar in another way, only the toolbar and the window buttons
//  hide.
//

import Cocoa

/// When the title bar hides by itself.
enum TitleBarHiding: String, CaseIterable {
    case never, viewer, always

    static let key = "titleBarHiding"
    /// The checkbox that was here before the three choices.
    static let oldKey = "autoHideToolbar"

    /// The choice in the preferences. Who had chosen the checkbox, on or off, keeps what it did.
    static func stored(in defaults: UserDefaults = .standard) -> TitleBarHiding {
        if let choice = defaults.string(forKey: key).flatMap(TitleBarHiding.init) { return choice }
        guard let wasOn = defaults.object(forKey: oldKey) as? Bool else { return .viewer }
        return wasOn ? .always : .never
    }

    /// The choice at work. A new one goes to every window at once.
    static var current: TitleBarHiding {
        get { globalVar.titleBarHiding }
        set {
            guard newValue != current else { return }
            let hadPlaceholder = current == .always
            globalVar.titleBarHiding = newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: key)
            UserDefaults.standard.removeObject(forKey: oldKey)
            for case let controller as WindowController in (NSApp.delegate as? AppDelegate)?.windowControllers ?? [] {
                controller.applyTitleBarHiding()
                // The sidebar begins with a line that keeps clear of a bar that always hides
                if hadPlaceholder != (newValue == .always) { controller.paneViewControllers.forEach { $0.refreshTreeView() } }
            }
        }
    }

    private var title: String {
        switch self {
        case .never: return NSLocalizedString("Never", comment: "General settings, Auto-hide: the toolbar always stays on screen")
        case .viewer: return NSLocalizedString("Viewer", comment: "General settings, Auto-hide: the toolbar hides only in the windows that show an image or a video")
        case .always: return NSLocalizedString("All windows", comment: "General settings, Auto-hide: the toolbar hides in the windows with the thumbnails too")
        }
    }

    /// The option of the General pane.
    static func option() -> NSView {
        let menu = OptionMenu(allCases.map(\.title), value: { allCases.firstIndex(of: current)! }, change: { current = allCases[$0] })
        let label = NSTextField(labelWithString: NSLocalizedString("Auto-hide:", comment: "General settings, after the label 'Toolbar:': label of the menu 'Never / Viewer / All windows'"))
        let row = NSStackView(views: [label, menu])
        row.alignment = .firstBaseline
        row.spacing = 8
        return InfoButton.beside(row, NSLocalizedString("The toolbar and the tabs appear when you move the pointer to the top of the window. With 'Viewer' they hide only while an image or a video is open.", comment: "General settings: text of the ⓘ next to the menu 'Auto-hide'"))
    }
}

extension WindowController {

    /// The strip along the top edge of the window that brings the title bar back.
    static let titleBarRevealHeight: CGFloat = 40

    /// The view that holds the whole title bar. In full screen macOS moves it to a window of its own.
    private var titleBarContainer: NSView? {
        guard let container = window?.standardWindowButton(.closeButton)?.superview?.superview,
              container !== window?.contentView?.superview else { return nil }
        return container
    }

    private var isInFullScreen: Bool { window?.styleMask.contains(.fullScreen) == true }

    /// Whether the title bar hides by itself in this window, as it is now.
    var hidesTitleBar: Bool { window?.styleMask.contains(.fullSizeContentView) == true }

    /// Whether it has to: with 'Viewer' while every pane shows an image or a video, or is about to.
    private func shouldHideTitleBar(opening pane: ViewController?) -> Bool {
        switch TitleBarHiding.current {
        case .never: return false
        case .always: return true
        case .viewer:
            let panes = paneViewControllers
            return !panes.isEmpty && panes.allSatisfy { $0 === pane || $0.publicVar.isInLargeView }
        }
    }

    /// Settles the title bar for what the window shows now. Before a pane opens an image, with that
    /// pane: the image is then measured for the room it is going to have.
    func applyTitleBarHiding(opening pane: ViewController? = nil) {
        guard let window = window else { return }
        let hides = shouldHideTitleBar(opening: pane)
        // The bar comes back while the content is still under it, then the content goes down
        if !hides {
            // Over the thumbnails again, with their buttons and not with those of the image
            if isTitleBarHidden { updateToolbarSync() }
            showTitleBar()
        }
        if hides != hidesTitleBar {
            let frame = window.frame
            if hides { window.styleMask.insert(.fullSizeContentView) } else { window.styleMask.remove(.fullSizeContentView) }
            if window.frame != frame { window.setFrame(frame, display: false) }
        }
        if hides {
            if isPointerAtTitleBar { showTitleBar() } else { hideTitleBar() }
        }
        layoutTitleBarGround()
    }

    var isTitleBarShown: Bool {
        window?.toolbar?.isVisible == true && titleBarContainer?.isHidden != true
    }

    var isTitleBarHidden: Bool {
        titleBarContainer?.isHidden ?? (window?.toolbar?.isVisible == false)
    }

    /// The height of the title bar when it shows: the toolbar, and the tab bar when there are tabs.
    var titleBarHeight: CGFloat {
        let accessories = window?.titlebarAccessoryViewControllers.filter { !$0.isHidden } ?? []
        return accessories.reduce(Self.titleBarRevealHeight) { $0 + $1.view.frame.height }
    }

    /// The bottom edge of the title bar on show, on the screen; nil while hidden.
    private var titleBarBottomOnScreen: CGFloat? {
        guard isTitleBarShown, let container = titleBarContainer, let host = container.window else { return nil }
        return host.convertToScreen(container.convert(container.bounds, to: nil)).minY
    }

    /// The same in the coordinates of the window. In full screen the bar is not of this window.
    private var titleBarBottom: CGFloat? {
        guard !isInFullScreen, let bottom = titleBarBottomOnScreen else { return nil }
        return window?.convertPoint(fromScreen: NSPoint(x: 0, y: bottom)).y
    }

    /// How much of a view the title bar on show covers, from the top edge of the view.
    func titleBarOverlap(on view: NSView) -> CGFloat {
        guard let bottom = titleBarBottom else { return 0 }
        return max(0, view.convert(view.bounds, to: nil).maxY - bottom)
    }

    /// Whether a point of the window belongs to the title bar: the strip that brings it back and,
    /// while it shows, the whole of it.
    func isPointInTitleBar(_ point: NSPoint) -> Bool {
        guard let window = window, !isInFullScreen else { return false }
        return point.y > min(window.frame.height - Self.titleBarRevealHeight, titleBarBottom ?? .infinity)
    }

    /// Whether the pointer is at the top edge of the window or on the title bar, tabs included. In
    /// full screen the menu bar counts too: it is right above, and the pointer comes back from it.
    private var isPointerAtTitleBar: Bool {
        guard let window = window else { return false }
        let pointer = NSEvent.mouseLocation, frame = window.frame
        let top = isInFullScreen ? max(frame.maxY, window.screen?.frame.maxY ?? 0) : frame.maxY
        guard pointer.x >= frame.minX, pointer.x <= frame.maxX, pointer.y <= top else { return false }
        return pointer.y > min(frame.maxY - Self.titleBarRevealHeight, titleBarBottomOnScreen ?? .infinity)
    }

    /// Shows or hides the title bar by the position of the pointer: it comes back at the top edge
    /// of the window, and stays while the pointer is on it.
    func updateTitleBar() {
        guard hidesTitleBar else { return }
        if isPointerAtTitleBar {
            showTitleBar()
            layoutTitleBarGround()
        } else {
            hideTitleBar()
        }
    }

    /// Hides or shows the title bar as a whole. Before it shows, the toolbar and the tab bar take
    /// their places, so nothing slides on screen. False where that view is not to be found.
    @discardableResult
    func setTitleBarContainer(hidden: Bool) -> Bool {
        guard let container = titleBarContainer else { return false }
        if !hidden { container.superview?.layoutSubtreeIfNeeded() }
        container.isHidden = hidden
        // Tabs may have come or gone while it was hidden, and the buttons go below them
        if !hidden { (window?.contentViewController as? PaneContainerViewController)?.layoutPaneCloseButtons() }
        layoutTitleBarGround()
        // Again when the toolbar has taken its final height
        if !hidden { DispatchQueue.main.async { [weak self] in self?.layoutTitleBarGround() } }
        return true
    }

    /// Puts the ground under the title bar on show, and takes it away when it hides.
    func layoutTitleBarGround() {
        guard let content = window?.contentView else { return }
        let existing = content.subviews.lazy.compactMap { $0 as? TitleBarGround }.first
        guard hidesTitleBar, let bottom = titleBarBottom else {
            existing?.isHidden = true
            return
        }
        let ground = existing ?? TitleBarGround()
        if existing == nil { content.addSubview(ground) }
        let y = content.convert(NSPoint(x: 0, y: bottom), from: nil).y
        let frame = NSRect(x: 0, y: y, width: content.bounds.width, height: content.bounds.maxY - y)
        if ground.frame != frame { ground.frame = frame }
        ground.isHidden = false
    }

    /// Entering or leaving full screen, macOS moves the title bar and can show it again.
    func reapplyTitleBar() {
        if hidesTitleBar { setTitleBarContainer(hidden: false) }
        applyTitleBarHiding()
    }

    /// Every tab is a window with a title bar of its own: the other tabs follow the one on show,
    /// so choosing one doesn't make the bar blink. Just after, because a toolbar takes a few
    /// milliseconds to lay out.
    func matchTitleBarOfOtherTabs() {
        guard let window = window, let tabs = window.tabbedWindows, tabs.count > 1,
              window.tabGroup?.selectedWindow === window else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self = self, self.window?.tabGroup?.selectedWindow === self.window else { return }
            for case let other as WindowController in (self.window?.tabbedWindows ?? []).map(\.windowController) where other !== self && other.hidesTitleBar {
                if self.isTitleBarShown { other.showTitleBar() } else { other.hideTitleBar() }
            }
        }
    }
}

/// What the title bar stands on while it shows over the content. The system draws a ground under
/// a toolbar only over something that scrolls: over a bright photo the name of the file could not
/// be read. Same material and same line as the status bar at the bottom of the image.
final class TitleBarGround: NSVisualEffectView {
    private let line = NSBox()

    init() {
        super.init(frame: .zero)
        material = .titlebar
        blendingMode = .withinWindow
        state = .followsWindowActiveState
        autoresizingMask = [.width, .minYMargin]
        line.boxType = .separator
        line.frame = NSRect(x: 0, y: 0, width: 0, height: 1)
        line.autoresizingMask = [.width, .maxYMargin]
        addSubview(line)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Clicks go to the title bar above it
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
